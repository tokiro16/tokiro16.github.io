# Supabase 项目设置

这些值会进入浏览器打包结果，只能使用 Supabase 的公开 URL 和 anon key。
不要使用 `service_role` key。

## 1. 创建数据库表

在 Supabase 项目的 SQL Editor 中，粘贴并执行 `supabase/schema.sql`。

## 2. 配置本地环境

复制 `.env.example` 为 `.env.local`，填入：

- `PUBLIC_SUPABASE_URL`：Project Settings → API → Project URL
- `PUBLIC_SUPABASE_ANON_KEY`：Project Settings → API → Project API keys → anon public

然后运行 `npm run dev` 或 `npm run build`。

## 3. 配置 GitHub Actions

在 GitHub 仓库的 Settings → Secrets and variables → Actions 中添加：

- `PUBLIC_SUPABASE_URL`
- `PUBLIC_SUPABASE_ANON_KEY`

工作流会在构建时把它们注入静态页面。

## 数据说明

- `site_stats`：全站点赞总数。
- `site_likes`：访客 ID、北京时间日期和当天第几个赞；每个访客每天最多 10 个。
- `guestbook`：公开留言，保存名字、内容、粉笔颜色、时间，以及用于每日限制的访客标识和日期。
- 所有表都启用了 RLS，访客只能通过 SQL 中的函数读取或新增数据，不能直接改表。
- 访客标识保存在浏览器 localStorage 中。清除站点数据或更换浏览器后，会按新访客重新计算额度；这是无登录方案的正常限制。
- 已有项目升级“每天只能留一条”时，在 SQL Editor 执行 `supabase/migrations/20261208_guestbook_daily_limit.sql`。
