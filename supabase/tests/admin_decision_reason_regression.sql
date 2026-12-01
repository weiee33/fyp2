-- Append after admin_regression.sql within its rollback transaction.
select pg_temp.login_as('super_auth');
select pg_temp.test_error(
  'customer suspension rejects a nine-character reason',
  $case$select public.admin_mutate(
    'user_status',
    pg_temp.fixture_id('customer_user'),
    public.admin_detail('users', pg_temp.fixture_id('customer_user'))->>'version',
    '{"active":false,"reason":"too short"}'::jsonb
  )$case$,
  'P0001',
  'Provide a reason between 10 and 1000 characters'
);
