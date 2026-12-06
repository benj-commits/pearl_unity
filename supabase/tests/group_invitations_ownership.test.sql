-- Run after migrations 0001-0012 with `supabase test db`. Synthetic claims here have no auth.sessions rows; valid-session writes are tested by session_binding.local.mjs.
begin;
create extension if not exists pgtap with schema extensions;
select plan(8);
insert into auth.users (id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
values
('19000000-0000-4000-8000-000000000001','authenticated','authenticated','group-owner@test.invalid','',now(),'{}','{"display_name":"Owner"}',now(),now()),
('19000000-0000-4000-8000-000000000002','authenticated','authenticated','group-member@test.invalid','',now(),'{}','{"display_name":"Member"}',now(),now()),
('19000000-0000-4000-8000-000000000003','authenticated','authenticated','group-invitee@test.invalid','',now(),'{}','{"display_name":"Invitee"}',now(),now())
on conflict (id) do nothing;
update public.profiles set is_discoverable=true where id='19000000-0000-4000-8000-000000000003';
insert into public.conversations(id,kind,title,created_by) values
('29000000-0000-4000-8000-000000000001','group','Test group','19000000-0000-4000-8000-000000000001') on conflict do nothing;
insert into public.conversation_members(conversation_id,user_id,member_role) values
('29000000-0000-4000-8000-000000000001','19000000-0000-4000-8000-000000000001','owner'),
('29000000-0000-4000-8000-000000000001','19000000-0000-4000-8000-000000000002','member') on conflict do nothing;
set local role authenticated;
select set_config('request.jwt.claim.role','authenticated',true);
select set_config('request.jwt.claim.sub','19000000-0000-4000-8000-000000000001',true);
select set_config('request.jwt.claims', jsonb_build_object('role','authenticated','sub','19000000-0000-4000-8000-000000000001','session_id','99000000-0000-4000-8000-000000000001')::text,true);
select throws_ok($$select public.invite_group_member('29000000-0000-4000-8000-000000000001','19000000-0000-4000-8000-000000000003')$$,'42501','An active Pearl Unity session is required','unregistered group owner cannot call invite RPC');
select is((select count(*)::int from public.group_invitations where invited_user_id='19000000-0000-4000-8000-000000000003' and status='pending'),0,'unregistered owner cannot create an invitation');
select throws_ok($$select public.transfer_group_ownership('29000000-0000-4000-8000-000000000001','19000000-0000-4000-8000-000000000003')$$,'42501','An active Pearl Unity session is required','unregistered owner cannot call ownership RPC');
select throws_ok($$select public.transfer_group_ownership('29000000-0000-4000-8000-000000000001','19000000-0000-4000-8000-000000000002')$$,'42501','An active Pearl Unity session is required','unregistered owner cannot transfer ownership');
select is((select count(*)::int from public.conversation_members where conversation_id='29000000-0000-4000-8000-000000000001' and user_id='19000000-0000-4000-8000-000000000002' and member_role='owner'),0,'ownership did not change');
select is((select count(*)::int from public.conversation_members where conversation_id='29000000-0000-4000-8000-000000000001' and user_id='19000000-0000-4000-8000-000000000001' and member_role='admin'),0,'previous owner role did not change');
select set_config('request.jwt.claim.sub','19000000-0000-4000-8000-000000000003',true);
select set_config('request.jwt.claims', jsonb_build_object('role','authenticated','sub','19000000-0000-4000-8000-000000000003','session_id','99000000-0000-4000-8000-000000000003')::text,true);
select throws_ok($$select public.respond_group_invitation('29000000-0000-4000-8000-000000000001',true)$$,'42501','An active Pearl Unity session is required','unregistered invitee cannot accept an invitation');
select is((select count(*)::int from public.conversation_members where conversation_id='29000000-0000-4000-8000-000000000001' and user_id='19000000-0000-4000-8000-000000000003'),0,'unregistered invitee is not added to the group');
reset role;
rollback;
