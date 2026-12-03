const { test } = require('node:test');
const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { join } = require('node:path');
const { PGlite } = require('@electric-sql/pglite');

test('a verified provider may start only their own paid, confirmed service', async (t) => {
  const db = new PGlite();
  t.after(() => db.close());
  await db.exec(`
    create schema auth;
    create schema private;
    create role authenticated;
    create type booking_status as enum ('Confirmed','In-Progress','Completed');
    create table users(user_id uuid, auth_user_id uuid, role text, is_active boolean);
    create table provider_profiles(provider_id uuid,user_id uuid,verification_status text);
    create table customer_profiles(customer_id uuid,user_id uuid);
    create table bookings(booking_id uuid,provider_id uuid,customer_id uuid,booking_status booking_status,
      scheduled_datetime timestamptz,started_at timestamptz,completed_at timestamptz);
    create table payments(booking_id uuid,payment_status text);
    create table events(title text);
    create function private.customer_event(uuid,uuid,text,text,text) returns void language sql
      as $$insert into public.events values ($4)$$;
    create function auth.uid() returns uuid language sql as $$select current_setting('qa.actor')::uuid$$;
    grant usage on schema private to authenticated;
    alter table bookings enable row level security;
  `);
  await db.exec(readFileSync(join(__dirname, '../migrations/20261203120709_restore_provider_paid_progress.sql'), 'utf8'));
  const {randomUUID} = require('node:crypto');
  const [actor, user, provider, booking, unrelated] = Array.from({length:5}, () => randomUUID());
  await db.query("insert into users values($1,$2,'provider',true)", [user,actor]);
  await db.query("insert into provider_profiles values($1,$2,'Verified')", [provider,user]);
  await db.query("insert into bookings values($1,$2,null,'Confirmed',now(),null,null)", [booking,provider]);
  await db.query("select set_config('qa.actor',$1,false)", [actor]);
  await db.exec('set role authenticated');
  const start = id => db.query("select private.provider_booking_progress($1,'In-Progress')",[id]);
  await assert.rejects(start(unrelated), {code:'42501',message:'Booking not found'});
  await assert.rejects(start(booking), {code:'P0001',message:'Customer payment must succeed before service starts'});
  await db.exec('reset role');
  assert.equal((await db.query('select booking_status from bookings')).rows[0].booking_status,'Confirmed');
  await db.query("insert into payments values($1,'Success')",[booking]);
  await db.exec('set role authenticated');
  await start(booking);
  await db.exec('reset role');
  assert.equal((await db.query('select booking_status from bookings')).rows[0].booking_status,'In-Progress');
  assert.equal((await db.query('select title from events')).rows[0].title,'Service In-Progress');
});
