-- Rollback for 20261102000000_social.sql. DESTRUCTIVE for the social data only: leagues, friendships, referrals,
-- community groups, posts, reports, templates and social settings are deleted. XP, check-ins and every other table
-- are untouched.

begin;

drop function if exists public.template_delete(uuid);
drop function if exists public.template_use(uuid);
drop function if exists public.template_list(int, timestamptz);
drop function if exists public.template_publish(text, text, jsonb);
drop function if exists public.template_payload_ok(jsonb);
drop function if exists public.community_delete_post(uuid);
drop function if exists public.community_report(uuid, text);
drop function if exists public.community_feed(uuid, int, timestamptz);
drop function if exists public.community_post(uuid, text, text, uuid);
drop function if exists public.community_groups_list(int);
drop function if exists public.community_delete_group(uuid);
drop function if exists public.community_leave(uuid);
drop function if exists public.community_join_code(text);
drop function if exists public.community_members_today(uuid);
drop function if exists public.community_create_group(text, text);
drop function if exists public.referral_summary();
drop function if exists public.referral_redeem(text);
drop function if exists public.friends_overview();
drop function if exists public.shared_streak(uuid, uuid, date);
drop function if exists public.friend_remove(uuid);
drop function if exists public.friend_respond(uuid, boolean);
drop function if exists public.friend_request(text);
drop function if exists public.league_settle(date);
drop function if exists public.league_leave();
drop function if exists public.league_board();
drop function if exists public.league_join();
drop function if exists public.league_zone(int, int, int);
drop function if exists public.social_set(boolean, boolean, text);
drop function if exists public.social_get();
drop function if exists public.social_alias(uuid);

drop table if exists public.template_uses;
drop table if exists public.budget_templates;
drop table if exists public.community_reports;
drop table if exists public.community_posts;
drop table if exists public.community_members;
drop table if exists public.community_groups;
drop table if exists public.referrals;
drop table if exists public.friendships;
drop table if exists public.league_members;
drop table if exists public.leagues;
drop table if exists public.social_settings;

drop function if exists public.new_group_code();
drop function if exists public.new_invite_code();
drop function if exists public.social_week_start(date);
drop function if exists public.social_today();
drop function if exists public.social_uid();
drop function if exists public.social_fail(text, text);

commit;
