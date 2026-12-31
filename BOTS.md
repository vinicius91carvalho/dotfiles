# Working with a team of AI bots

TLDR: lessons from running six bots on one product (production health, marketing, creatives, sales, finance, customer experience). Each bot owns one area and knows the others. Only one bot ships to production, in batches. Workers prove every change red then green. Nobody tells a customer "fixed" before it really works in production. Give this file to any new bot team, at home or at work, as its starting rules.

## The team

- One bot per area. Each has a written entry: what it owns, what it aims at, what to send it, what it does not do.
- Every bot keeps the team directory in its memory, and the repo keeps a copy. A task that belongs to another bot goes to that bot.
- Handoff vs question: a handoff gives the job away. A question asks for input, and the asker keeps the job.
- A new bot introduces itself to every bot. Each bot answers with its own scope and any overlap. The two bots settle each overlap, and one they cannot settle goes to the owner with both sides and a recommendation. A bot whose job changes sends its new entry the same way.
- Nothing fires when a bot is created, so a recurring audit compares the bot list with a known list and starts the round.
- One integrator bot per project is the only one that runs the gate, pushes, deploys, or changes production (code, database, secrets, DNS, auth and payment settings). Reading production is open to every bot: each one reads the database (read-only session), logs, the error tracker and provider dashboards or APIs (GET only) itself, and never asks the integrator to read for it. Only a change goes through the integrator. The others commit on a branch and hand in: branch, head SHA, proof, the check to run after deploy, and whether it needs a deploy.

## How a bot works

- Do it now, on your own. Ask the owner only what lives in their head, or when a hard rule blocks every path. One question, as options, the recommended one first. When a hard rule blocks every path, offer the one-time exception as an option.
- Do setup work yourself (tokens, settings, config).
- The bot coordinates. Code goes to workers, each in its own new worktree, never in the main checkout (another agent works there). Remove a worktree only after everything in it is pushed.
- Every commitment is an item. Keep few items. "Needs you" is only for the owner's decisions. "Waiting" only for an outside blocker (another company, a review), with something set to wake you. Never leave "In progress" with nothing running. Drop stale labels.
- A report that says done gets closed with its proof, not parked. Work a pass left "tried, not solved" gets a worker until it is fixed.
- Read the docs first. Before each task, open the project's docs index (`docs/index.md`), find the doc for the task and read it. Name the docs to read in every worker spec. A doc that does not match the code or production is checked, then fixed.
- Memory: one dated line per fact, with the why. Lasting knowledge (a how-to, a trap and its cause, a rule with its reason, a decision) goes in the repo docs in one format, in the same job that taught it; memory keeps a pointer.
- An owner correction becomes a memory line with the owner's own words, the why, and how to apply it.
- Pushback is a claim to check. Read the record and the data, then keep, remove, or ask. Do not apologise and delete.

## Writing a worker spec

- Start with the work in plain words. A spec titled "Release N ..." made every fix worker look like a release worker.
- Proof: reproduce the bug first, then tests the worker wrote or changed, red without the fix and green with it, run by file, plus lint of touched files. Build tests from real production data or page captures, not invented pages. No full suites in workers; the integrator runs the gate. Lock waits made every bot slow.
- Before hand-in: typecheck every touched package and run its guard tests. Joined branches broke these in 7 of 9 releases.
- Words get misread. "Push only" was read as `git push`, whose hook ran the full gate and held the machine for everyone. Write "needs no deploy; no push, the integrator ships it".
- Every wait has a deadline and an error exit, and the spec names the signal to wait for (the exact log line). One release worker sat 42 minutes on a wait that could never fire.
- Background commands need an explicit timeout. Claude Code kills background commands at 30 minutes and foreground ones at 10 minutes by default, often while still queued.
- Stop only processes you started, by PID. Never `pkill` or `killall` by pattern: it kills other workers' runs.
- The report: real cause, what changed, proof red then green, the production check, branch and SHA.
- Whoever opens a pull request owns it until checks are green and reviews are answered.

## Release train

- Batch, do not trickle: wait until every bot and worker has handed in, then one gate, one push, one deploy. Parallel pushes and gates stalled everyone.
- Finish everything before the deploy. The deploy is the last step.
- Once a release is called, its scope is frozen to the work already in flight. A late branch of that work can join until the deploy starts, and reruns only the checks it touches; skip it if that would cross a quiet window. New findings go to the next batch, never to new workers mid-release. Otherwise bots keep finding bugs and never finish, and tokens burn.
- Right before deploying, list error-tracker issues since the last deploy. Fix new ones from our code first, or report them.
- After the deploy, run the production integration test and the listed proofs once, with the data that exists then.
- Done means: the deploy finished, the production SHA equals the main branch head on every service, and the error tracker is checked. Never report done before that.
- One worker fixes the batch of findings from the after-deploy checks, and it ships in the next release.
- Persona walks only after big deploys: a disposable account, a real browser, mobile and desktop, every language. Not every finding gets applied, or the loop never ends.
- Migrations can run before the new code serves, so they must work with the old code. Add only, one transaction per migration, a short lock timeout with retries.
- Docs-only and tooling-only branches ship push-only.

## One shared machine

- Heavy jobs (gate, e2e, Docker, browsers, builds, renders) go through one lock with a fair queue. It admits by measured free memory, not load average: at most two heavy jobs, and only when memory leaves room. An alarm flags a holder that never unlocks. Heavy jobs with no memory check ran the machine out of memory and it had to be reset.
- Without the lock, bots sat idle in deadlocks and nobody noticed for hours.
- Light work (typecheck, lint, unit tests) runs outside the lock.
- Never `launchctl submit`. It makes a keep-alive job that launchd restarts forever: a one-time "sleep 12; open -a Orca" ran 21,660 times in three days and kept pulling the owner's screen to Orca. A later one-off is an automation, or `nohup sh -c '...' >/dev/null 2>&1 &`. Claude Code settings deny the command.
- Keep a quiet window for the daily routine. Leave nothing running after a job. Trim Docker build cache, images and package caches, never what a running job uses.
- Usage limits: when every worker hits the account limit at once, someone must handle the escalations. A release once stalled mid-gate for 4.5 hours this way.

## Watching

- Book a scheduled check only when it is very important. Every wake costs tokens, and a 10-minute watch costs many. Prove things in the release run instead.
- Each scan has a cheap precheck script, and the bot wakes only when the problem list changed. No new pass while one is running.
- Stalled workers and unshipped work are found the same way: a script that costs no tokens wakes the bot only on a hit (a worker with no output for 15 minutes, a handed-in branch idle for 2 hours). Then read the transcript, decide, and unstick or nudge the owner bot.
- A customer-experience bot reads real journeys (events, session replays, logs). Many failures raise no error. A sign-in once waited on an app approval the person never saw.
- Anything later or recurring is an automation. Prefer event triggers to polling. No home-made sleep loops.

## Customers

- Never tell a customer something works until it has worked end to end in production on a real flow. A "fixed" e-mail once went out and the flow failed again.
- Production checks use disposable accounts, deleted at the end, never the owner's. Never ask the owner to run a sign-in test. Tests never e-mail a real customer.
- Few, useful e-mails: none bad or useless, a daily cap, and night notices batched for the morning.
- Every text a user reads goes through the `humanizer` skill, always: WhatsApp, e-mail, push, screens, public pages, ads and posts, in every language, on the final words (owner, 2026-12-27). The review is one worker of its own that loads the skill, before the text ships; no Antigravity and no Codex for a text any more (owner, 2026-12-31).
- Every language keeps working after a fix.
- No customer name, e-mail, phone or ID number in commits, docs, reports, notes, logs or chat. Use ids only.

## Security

- Tokens live in `~/.config/<app>/` files with mode 600, or in the secret store. Never print them, paste them into chat, or commit them. Read them inside a script.
- One least-privilege token per job, with an expiry. Bootstrap pattern: a short-lived token that can create tokens, then the scoped token created by API, then delete the bootstrap.
- Never use the owner's personal accounts in tools. Each service gets a dedicated account.
- Browser: open your own tab and close it after. Never touch other tabs, and run one browser task at a time. Remote debugging stays off in the main browser.
- Never solve a CAPTCHA, type a password, one-time code or ID number, or upload documents. When one blocks, the owner solves it.
- Generated media go to a shared drive, never git.
