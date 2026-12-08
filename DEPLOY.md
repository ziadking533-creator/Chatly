# Chatly online — Supabase + Vercel

Real 1:1 chat in the browser. Accounts are **@username + password**, passwords are hashed by
Supabase Auth, and messages arrive live through Supabase Realtime.

## 1. Database setup

**Existing project (upgrade):** Dashboard → **SQL Editor** → **New query**, paste all of
`SUPABASE-ACCOUNTS.sql`, **Run**. It adds password accounts without touching existing rows.

**Brand-new project:** run `SUPABASE-SETUP.sql` first, then `SUPABASE-ACCOUNTS.sql`.
(`SUPABASE-SETUP.sql` deletes all chat tables, so never re-run it on a live project.)

## 2. Turn off email confirmation (required)

Dashboard → **Authentication** → **Sign In / Providers** → **User Signups** → turn
**Confirm email** **off** and save.

Chatly maps a username to an internal address (`<username>@chatly.local`); no email is ever
sent or shown. If confirmation is on, Supabase waits for an email that cannot be delivered and
signup never completes.

## 3. Deploy

The app has the project URL and publishable key embedded, so there is nothing to paste at
runtime. To point it at another project, edit `cfg` near the top of the script in `index.html`.

Browser-only deploy:

1. Create a public GitHub repo and upload `online/index.html` to its root.
2. vercel.com → **Add New…** → **Project** → import the repo → **Deploy**.
3. Every commit to `main` redeploys automatically.

Terminal alternative:

```powershell
cd "C:\Users\hp\Documents\Default Project\online"
npx vercel
npx vercel --prod
```

## 4. Use it

1. Open the Vercel link → **Create account**.
2. Pick a username (`amina1`) and a strong password: 10+ characters with uppercase,
   lowercase, a number and a symbol. The checklist and strength bar update as you type.
3. Log in any time with the same username and password. The session is remembered in that
   browser until you press **Log out**.
4. Send the link to a friend. They create their own account, then you tap **＋**, search their
   `@username`, tap the result and start chatting.

## 5. What is enforced

- **Unique usernames.** A case-insensitive unique index plus a pre-check; if the name is taken
  you get "@name is already taken" and nothing is created.
- **Strong passwords.** The UI blocks weak passwords before signup, and Supabase Auth stores
  only a bcrypt hash — the app never stores or transmits a plain-text password.
- **Private writes.** Row-level security ties every profile, chat and message write to the
  logged-in user (`auth.uid()`); you cannot post as someone else or delete their messages.
- **Live messaging** with reply, copy, edit, delete, delete-for-me, attachments (image or
  document up to 10 MB), unread badges, online dots and read ticks.
- **Mobile layout** with a always-visible **⋮** button on every message, plus long-press and
  right-click menus on desktop.

## 6. Troubleshooting

| Problem | Fix |
|---|---|
| "relation does not exist" / RLS errors | Run `SUPABASE-ACCOUNTS.sql` (or both scripts on a fresh project) |
| "Account created — switch to Log in" and login fails | Turn **Confirm email** off (step 2) |
| "Wrong username or password" for a name that existed before passwords | That old profile has no password. Pick a new username; passwords cannot be added to it automatically |
| Messages do not arrive | Both people must use the same deployed site / Supabase project |
| "No user @…" | That person has not created an account yet |
| Project paused | Free Supabase projects pause when idle — open the dashboard to resume |
| Rate limit after many test signups | Supabase limits signups per hour; wait or raise it in **Authentication → Rate Limits** |

## 7. Privacy

- Passwords are handled by Supabase Auth (bcrypt) and are never stored by Chatly.
- Profiles are searchable by username so friend requests work; chats and messages are readable
  by any signed-in user of this project (RLS restricts writes, not reads). For a public launch,
  tighten the select policies to chat participants only.
