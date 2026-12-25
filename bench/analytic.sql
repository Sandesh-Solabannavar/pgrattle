-- name: count
select count(*) from pgbench_accounts;
-- name: filter_sum
select sum(abalance), avg(aid) from pgbench_accounts where aid % 7 = 3;
-- name: group_by
select bid, count(*), sum(aid), min(aid), max(aid) from pgbench_accounts group by bid order by bid;
-- name: group_many
select count(*) from (select aid % 100000 as k, count(*) as n from pgbench_accounts group by aid % 100000) t where n > 1;
-- name: join
select b.bid, count(*), sum(a.aid) from pgbench_accounts a join pgbench_branches b on a.bid = b.bid group by b.bid order by b.bid;
-- name: top_n
select aid, bid from pgbench_accounts order by aid % 1000 desc, aid limit 10;
-- name: text_scan
select count(*) from pgbench_accounts where filler like '%x%';
-- name: range
select count(*), sum(aid) from pgbench_accounts where aid between 100000 and 150000;
