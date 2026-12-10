const {test} = require('node:test');
const assert = require('node:assert/strict');
const {readFileSync,readdirSync} = require('node:fs');
const path = require('node:path');
const {PGlite} = require('@electric-sql/pglite');

test('customer transitions create the right inbox and private device jobs', async () => {
  const db = new PGlite();
  const titles = async () => (await db.query(
    "select payload->>'title' title from private.delivery_outbox order by serial"
  )).rows.map(row => row.title);
  try {
    await db.exec(`begin;
      create schema private; create schema auth; create schema cron;
      create role anon; create role authenticated;
      create function cron.schedule(text,text,text) returns integer language sql as 'select 1';
      create table public.users(user_id uuid primary key, role text, is_active boolean);
      create table public.customer_profiles(customer_id uuid primary key, user_id uuid);
      create table public.bookings(booking_id uuid primary key, customer_id uuid,booking_status text,
        accepted_at timestamptz,started_at timestamptz,reservation_expires_at timestamptz,cancellation_reason text);
      create table public.payments(booking_id uuid,payment_status text);
      create table public.booking_disputes(dispute_id uuid primary key,opened_by uuid,booking_id uuid,status text,resolution text);
      create table public.notifications(notification_id uuid primary key default gen_random_uuid(),user_id uuid,booking_id uuid,
        notification_type text,title text,message text,event_key text,deep_link text);
      create table private.push_devices(id uuid default gen_random_uuid(),user_id uuid,session_id uuid,language text,updated_at timestamptz default now());
      create table auth.sessions(id uuid,not_after timestamptz);
      create table private.delivery_outbox(serial serial,kind text,dedupe_key text unique,device_id uuid,notification_id uuid,payload jsonb,expires_at timestamptz);
      create function private.customer_event(uuid,uuid,text,text,text) returns void language sql as
        'insert into public.notifications(user_id,booking_id,notification_type,title,message) values($1,$2,$3,$4,$5)';
      insert into public.users values(gen_random_uuid(),'customer',true);
      insert into public.customer_profiles select gen_random_uuid(),user_id from public.users;
      insert into auth.sessions values(gen_random_uuid(),null);
      insert into private.push_devices(user_id,session_id,language) select user_id,id,'ms' from public.users,auth.sessions;
    `);
    await db.exec(readFileSync(path.join(__dirname,'../migrations/20261202000001_customer_booking_alerts.sql'),'utf8'));
    await db.exec(`create trigger customer_push_delivery after insert on public.notifications
      for each row execute function private.queue_customer_push();
      insert into public.bookings(booking_id,customer_id,booking_status,accepted_at,reservation_expires_at)
        select gen_random_uuid(),customer_id,'Confirmed',now()-interval '40 minutes',now()-interval '10 minutes' from public.customer_profiles;
      select private.notify_customer_payment_deadlines(); select private.notify_customer_payment_deadlines();`);
    assert.deepEqual(await titles(),['Payment window ended']);
    await db.exec(`insert into public.payments select booking_id,'Success' from public.bookings;
      update public.bookings set booking_status='Expired';
      update public.bookings set booking_status='Expired';
      insert into public.booking_disputes select gen_random_uuid(),user_id,null,'Open',null from public.users;
      update public.booking_disputes set status='Resolved',resolution='Private support response';
      update public.booking_disputes set resolution=resolution;
      insert into public.notifications(user_id,booking_id,title,message)
        select user_id,booking_id,'Refund update','Your refund could not be completed. Contact support in Help Centre.' from public.users,public.bookings;
    `);
    assert.deepEqual(await titles(),['Payment window ended','Provider did not start the service in time','Support response','Refund failed']);
    const support = (await db.query("select * from public.notifications where event_key='support.response'")).rows[0];
    assert.match(support.deep_link,/^support\//);
    assert.equal(support.booking_id,null);
    assert.doesNotMatch(JSON.stringify((await db.query('select payload from private.delivery_outbox')).rows),/Private support response/);
    await db.exec(`update public.bookings set booking_status='In-Progress',started_at=now(); update public.bookings set booking_status='Expired';
      update public.bookings set booking_status='Pending';
      update public.bookings set booking_status='Cancelled',cancellation_reason='System auto-cancelled: Provider did not accept in time';`);
    assert.deepEqual((await titles()).slice(-2),['Service completion overdue','Provider did not confirm in time']);
    await db.exec(`alter table public.bookings add column scheduled_datetime timestamptz, add column cancelled_at timestamptz;
      create table public.booking_status_history(booking_id uuid,new_status text);
      create role service_role;
      create table private.customer_deletions(auth_user_id uuid,user_id uuid,completed_at timestamptz);
      update public.bookings set booking_status='Cancelled',accepted_at=now()-interval '2 days',
        scheduled_datetime=now()-interval '1 day',cancelled_at=now(),started_at=null,
        cancellation_reason='System auto-cancelled: Provider did not start the job in time.';
    `);
    const migration = readFileSync(path.join(__dirname,'../migrations',readdirSync(path.join(__dirname,'../migrations')).find(f=>f.endsWith('_reconcile_customer_booking_expiry.sql'))),'utf8');
    await db.exec(migration);
    assert.equal((await db.query('select booking_status from public.bookings')).rows[0].booking_status,'Expired');
    await db.exec(`update public.bookings set booking_status='Confirmed';
      insert into public.bookings(booking_id,customer_id,booking_status,accepted_at)
      select gen_random_uuid(),customer_id,'Confirmed',now()-interval '31 minutes' from public.customer_profiles;
      select private.notify_customer_payment_deadlines(); select private.notify_customer_payment_deadlines();`);
    assert.deepEqual((await db.query('select booking_status from public.bookings order by booking_status')).rows.map(x=>x.booking_status),['Confirmed','Expired']);
    await db.exec('rollback');
  } finally { await db.close(); }
});
