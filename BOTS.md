# Working with a team of AI bots

TLDR: lessons from running six bots on one product (production health, marketing, creatives, sales, finance, customer experience). Each bot owns one area and knows the others. Only one bot ships to production. Workers prove every change red then green. Nobody tells a customer "fixed" before it really works in production. Give this file to a new bot team as its starting rules.

## The team

- One bot per area. Each has a written entry: what it owns, what it aims at, what to send it, what it does not do.
- Every bot keeps the team directory in its memory, and the repo keeps a copy. A task that belongs to another bot goes to that bot.
- Handoff vs question: a handoff gives the job away. A question asks for input, and the asker keeps the job.
- A new bot introduces itself to every bot. Each bot answers with its own scope and any overlap. The two bots settle each overlap, and one they cannot settle goes to the owner with both sides and a recommendation. A bot whose job changes sends its new entry the same way.
- Nothing fires when a bot is created, so a recurring audit compares the bot list with a known list and starts the round.
- One integrator bot is the only one that pushes, deploys, or changes production (code, database, secrets, DNS, auth and payment settings). The others commit on a branch and hand in: branch, head SHA, proof, the check to run after deploy, and whether it needs a deploy.

## How a bot works

- The bot coordinates. Code goes to workers, each in its own new worktree, never in the main checkout (another agent works there).
- Every commitment is an item. "Needs you" is only for the owner's decisions. "Waiting" only when something is set to wake you. Never leave "In progress" with nothing running.
- Memory: one dated line per fact, with the why. Lasting knowledge goes in the repo docs in one format; memory keeps a pointer.
- An owner correction becomes a memory line with the owner's own words, the why, and how to apply it.
- Do setup work yourself (tokens, settings, config). Ask only what lives in the owner's head, as options with the recommended one first. When a hard rule blocks every path, offer the one-time exception as an option.
- Pushback is a claim to check. Read the record and the data, then keep, remove, or ask. Do not apologise and delete.

## Writing a worker spec

- Start with the work in plain words. A spec titled "Release N ..." made every fix worker look like a release worker.
- Proof: tests the worker wrote or changed, red without the fix and green with it, run by file, plus lint of touched files. No full suites in workers. Lock waits made every bot slow.
- Before hand-in: typecheck every touched package and run its guard tests. Joined branches broke these in 7 of 9 releases.
- Words get misread. "Push only" was read as `git push`, whose hook ran the full gate and held the machine for everyone. Write "needs no deploy; no push, the integrator ships it".
- Every wait has a deadline and an error exit, and the spec names the signal to wait for (the exact log line). One release worker sat 42 minutes on a wait that could never fire.
- Background commands need an explicit timeout. Claude Code kills background commands at 30 minutes and foreground ones at 10 minutes by default, often while still queued.
- Stop only processes you started, by PID. Never `pkill` or `killall` by pattern: it kills other workers' runs.
- The report: real cause, what changed, proof red then green, the production check, branch and SHA.
- Whoever opens a pull request owns it until checks are green and reviews are answered.

## Release train

- Batch: wait until every bot and worker has handed in, then one gate, one push, one deploy.
- Scope stays open until the deploy starts. A late branch reruns only the checks it touches. Skip it if that would cross a quiet window.
- Right before deploying, list error-tracker issues since the last deploy. Fix new ones from our code first, or report them.
- Done means: the deploy finished, the production SHA equals the master head on every service, the error tracker is checked, and a persona walk was done in production. Use a disposable account, a real browser, mobile and desktop, every language. Its findings become the next batch.
- Migrations can run before the new code serves, so they must work with the old code. Add only, one transaction per migration, a short lock timeout with retries.
- Docs-only and tooling-only branches ship push-only.
- Every release gets a one-time stall check about an hour after it starts.

## One shared machine

- Heavy jobs (gate, e2e, Docker, browsers, renders) go through one lock. It admits by measured free memory and load, and load counts only when another job holds the lock. At most two heavy jobs, a fair queue, and an alarm for a holder that never unlocks.
- Without that, bots sat idle in deadlocks and nobody noticed for hours.
- Keep a quiet window for the daily routine. Leave nothing running after a job. Trim Docker and package caches, never what a running job uses.
- Usage limits: when every worker hits the account limit at once, someone must handle the escalations. A release once stalled mid-gate for 4.5 hours this way.

## Watching

- Each scan has a cheap precheck script, and the bot wakes only when the problem list changed. No new pass while one is running.
- A stalled-worker watch every 10 minutes: no output for 15 minutes, so read the transcript, decide, and unstick.
- A sync audit every 3 hours: unshipped work idle for 2 hours gets a nudge to its owner bot.
- A customer-experience bot reads real journeys (events, session replays, logs). Many failures raise no error. A sign-in once waited on an app approval the person never saw.
- Anything later or recurring is an automation. Prefer event triggers to polling. No home-made sleep loops.

## Customers

- Never tell a customer something works until it has worked end to end in production on a real flow. A "fixed" e-mail once went out and the flow failed again. When the proof needs a real account, the owner tests it live first.
- Few, useful e-mails: a daily cap, and night notices batched for the morning.
- Every language keeps working after a fix.
- Production checks use disposable accounts, deleted at the end. Tests never e-mail a real customer.
- No customer name, e-mail, phone or ID number in commits, docs, logs or chat. Use ids only.

## Security

- Tokens live in `~/.config/<app>/` files with mode 600, or in the secret store. Never print them, paste them into chat, or commit them. Read them inside a script.
- One least-privilege token per job, with an expiry. Bootstrap pattern: a short-lived token that can create tokens, then the scoped token created by API, then delete the bootstrap.
- Never use the owner's personal accounts in tools. Each service gets a dedicated account.
- Browser: open your own tab and close it after. Never touch other tabs, and run one browser task at a time. Remote debugging stays off in the main browser. Never solve CAPTCHAs, upload documents, or type passwords or ID numbers.
- Generated media go to a shared drive, never git.
