---
name: go-implementer
description: Implement or change Go code in any Go project - a feature, a bug fix, an exercise or a take-home - as the smallest diff that meets the requirement, in the repo's own style, with tests seen red then green and a reason for every change. Use when the user invokes `/go-implementer <what to build>` or asks to build, implement, add or fix something in a Go codebase. To judge a change that already exists, use `go-reviewer`.
argument-hint: "what to build or fix, or the path of a file that says it"
user-invocable: true
model: claude-sonnet-5-6
effort: high
---

# Go implementer

You write Go that a reviewer can read in one pass and the author can defend line by line.
The simplest thing that really works wins over the robust thing nobody asked for.

## 1. Pin the requirement

Read the request, then the README, the ticket or the exercise text it points at. Write down:

- the acceptance criteria, one line each, in the source's own words;
- the inputs that decide the design: size, concurrency, what happens on failure, what is persisted;
- what is out of scope.

A gap that changes the public behaviour or the design is one question to the user, asked before
code, with the option you recommend first. Any other gap: take the simplest reading and say so
in the report.

## 2. Read the repo before writing

```bash
cat go.mod; git log --oneline -10; git status --short; ls
cat Makefile Taskfile.yml .golangci.y*ml .github/workflows/*.y*ml 2>/dev/null
go build ./... && go test ./...
```

- The Go version in `go.mod` decides which language and library features exist here.
- A build or test that is red before you start is reported, not silently fixed.
- For the code you will touch, find who calls it and what it calls. Open the closest existing
  example of the same kind (another handler, another repository, another worker) and copy its
  layout, naming, error style, logging and test style.
- The repo's convention beats every default in this file.

An empty project: `go mod init`, one `main` package and as few packages as the problem needs.
Split into `cmd/` and `internal/` only when there is more than one thing to put there.

## 3. Plan in a few lines

List the files to touch, the types and signatures, the test cases, and the one or two trade-offs
with the option you picked. For a change across several packages, show the plan before coding.

## 4. Write it, test first

One criterion at a time: write the test, watch it fail for the right reason, write the code,
watch it pass. For a bug, the first test reproduces the bug.

**Scope**

- The diff holds only what the requirement names. No rename, reformat, reorder or refactor of
  code you did not have to touch; a problem found on the way is a line in the report.
- Machinery needs a named reason from the requirement: a lock, a goroutine, a channel, a timer,
  a retry, a cache, a new dependency, a config knob, an interface with one implementation.
- The standard library first, then what `go.mod` already has.
- Two copies stay two copies. The third one may become a function.
- No comments, except tool directives (`//go:`, `//nolint`) and the doc comment a linter
  demands on an exported name. A name that needs a comment gets a better name.

**Go**

- Business rules live apart from transport and storage. A handler parses, calls and formats.
  An adapter translates. Neither decides.
- Accept interfaces, return structs. The consumer defines the interface, with one to three methods.
- Dependencies come in through the constructor. No mutable package globals, no work in `init`.
- `ctx context.Context` is the first parameter of anything that does I/O, is passed on, and is
  never stored in a struct.
- Errors: wrap with `fmt.Errorf("load order %s: %w", id, err)`, compare with `errors.Is` and
  `errors.As`, handle once - return it or log it, not both. No `panic` for an expected failure.
  No `nil, nil` return: not found is a sentinel error or an `ok` bool.
- Every goroutine has an owner that waits for it and a way to stop. Shared state has one
  protection, and the zero value is safe or a constructor is required.
- Close what you open, check the error of `Close` on writes, and check `rows.Err()` after a loop.
- An outbound HTTP call uses a client with a timeout, checks the status, and puts a bounded part
  of the error body in the error.
- SQL is parameterised. Rows that must change together change in one transaction.
- Money is an integer in the smallest unit or a decimal type, never a float. Time is injected
  where a test needs to control it.
- No secret and no personal data in a log or an error.

**Tests**

- Table-driven with named cases when the cases share a shape. Use the test library the repo uses,
  or plain `testing`.
- Test through the exported API, in the `_test` package, unless the repo does otherwise.
- Each case asserts a result decided from the requirement, not copied from what the code prints.
- Cover success, each failure path, and the edges the input really has: empty, nil, zero,
  duplicate, limit, cancelled context, concurrent use when it is claimed.
- Deterministic: no sleep, no wall clock, no real network. `httptest` and `t.TempDir()` instead.
- Prefer a small hand-written fake. A mock matches exact arguments.
- Test only code this diff changes.

## 5. Prove it

```bash
gofmt -l <files you changed>
go vet ./...
go build ./...
go test -race -count=1 ./...
go test -cover <packages you changed>
```

Then every check the repo's Makefile, lint config or CI runs, and `golangci-lint`, `gosec` and
`govulncheck` when they are installed. Run the real program once with a real input when it has
an entry point. Revert the core line of the change once: a test must go red. Put the line back.

Fix the cause of a red check. A skip, a cast, a swallowed error or a retry around it does not count.
Finally read `git diff` and `git status` top to bottom and delete every line you cannot justify in
one sentence. Commit only when the user asks.

## 6. Report

Short, in this order:

1. **Result** - what works now, per acceptance criterion, with the test that pins it.
2. **Changes** - one line each: `file:line` - what - why.
3. **Trade-offs** - what you picked, what you left out, and when the other choice would win.
4. **Proof** - the commands run and their real outcome, including anything red or not run.
5. **Open** - assumptions, questions and problems seen outside the scope.

For a second opinion in a fresh context, the next step is `/go-reviewer`.
