---
name: grill-ui
description: Run the grilling interview (the `grilling` skill, plus `domain-modeling` for glossary and ADRs) on a local browser page instead of in chat. Questions appear as cards, answerable in any order, with one Send button. Use when the user says "grill ui", invokes /grill-ui with a topic (optionally --ratings), or says "/grill-ui resume".
---

# grill-ui

`$SKILL` is this skill's base directory. The page and its server are plain Node, no install:
`node $SKILL/ui/server.mjs <command>`.

This skill owns **only the channel**: where questions are shown and answers come back. The
interview itself belongs to other skills, loaded fresh every run. Never copy, paraphrase or
extend their method here; if you catch yourself deciding *what* to ask or *when to stop*, that
is their job, not this file's.

## Start (`/grill-ui <topic>`)

1. Load the method with the Skill tool: `grilling`, then `domain-modeling`. Skip
   `domain-modeling` only if the user asked for no docs. If a skill is missing, say which one
   and stop. Do not fall back to a remembered version.
   If the user gave no topic (a bare `/grill-ui`), ask for it in one line in the terminal
   first; the page needs a title.
2. From the project directory run
   `node $SKILL/ui/server.mjs new --topic "<topic>" --intent "<the user's goal, 1-2 sentences>"`.
   It prints one JSON line; keep `session`.
3. Run the loaded method's first step (explore, form the first round) and publish it as cards
   (see Channel). Include `"agent": { "status": "waiting" }`.
4. Start the server and listen (see Listening). Open it with `--open` on Start only.
5. Print ONE line: the URL, and how many questions wait. Return to listening.

## Channel: how the loaded skills' output becomes cards

Whenever the loaded skills would put a question to the user in chat, or wait for a reply, do
it on the page instead:

- **A round is a patch of new questions.** The loaded skill sets how many per round (the
  whole frontier); do not cap it. Each question needs `id` (`q1`, `q2`… never reused),
  `round`, `title`, `body`, `rec`.
- **Format mapping.** The skill's question title → `title`; its body → `body`; its
  recommended answer → `rec.text` (`rec.why` is optional: use it only for reasoning the skill
  produced). When the body offers discrete choices, put them in `options` as `{k,text}`
  (A, B, …) and recommend with `rec.option`, or `rec.options` plus `multi: true` for
  pick-any questions. Otherwise leave `options` empty. Word every card so Accept means "yes,
  your recommendation".
- **Everything the skills ask goes through cards**, not only the numbered round: a glossary
  term to confirm, a conflict with `GLOSSARY.md`, "offer an ADR" (options: write it / skip),
  and the closing "do we share an understanding?" check (that one is the Finish button).
- **Do not add anything the skills lack:** no importance `level`, no `ratings`, no `axes`, no
  `terms` panel unless `domain-modeling` produced a term worth showing there. The one
  exception is the opt-in Ratings section below, and only when the user asked for it.
- **Facts are not cards.** Look them up as the loaded skill says.
- **Writes happen as the skills say.** `domain-modeling` updates `GLOSSARY.md` and writes ADRs
  in the repo, inline. Mention it in `note` or the next card's `body` ("added Customer to
  GLOSSARY.md"). This skill writes no document of its own.
- **When the frontier is empty**, add no questions and set `note` to a short sentence saying
  every branch is settled and Finish is next.
- **Finish** is the user confirming a shared understanding. Only after it may you act on the
  grill, as the loaded skills direct. Patch `"finished": {}` (the server stamps `at`) together
  with `"agent": { "status": "waiting" }`, stop the server (TaskStop on the Monitor, or the
  `pid` in `<session>/server.json`), print one line, and continue as the skills direct.

The page renders inline markdown only (bold, italics, `code`, http(s) links). No lists,
tables, headings or code blocks: write prose.

## Ratings (opt-in: only when the user says `/grill-ui --ratings` or asks for ratings)

Off by default. When on, it is a **read-only annotation** of questions the loaded skills have
already written. It must never influence the interview:

- Decide the question, its options and the recommendation first, exactly as the loaded skills
  direct. Only then annotate. Ratings never change what is asked, how many questions a round
  has, their order, the options offered, or which one you recommend.
- If a rating disagrees with your recommendation, keep the recommendation and keep the honest
  rating. Never adjust either to match the other.
- Add nothing to `body` or `rec` for the sake of ratings. No weakest-axis sentence, no extra
  prose.
- Annotation is two optional fields: `ratings` on each option of a question that has options,
  `{ "<axis>": "good|mixed|poor|na" }`, and a `level` with a one-line `levelReason`.
  Axes (the default four, never changed mid-grill): `ux` (how it feels to the person using
  it), `correct` (works as intended, fits the system, not a burden to maintain), `risk` (what
  can go wrong and how badly, including lock-in), `cost` (the recurring bill each time it runs:
  money, tokens, latency; never build effort).
  `level`: `skim` (low stakes), `check` (high stakes, clear answer), `careful` (high stakes,
  close call), `yours` (pure preference you cannot judge, such as naming; give no ratings on
  it). The page shows these as a pill and coloured chips.
- Skip annotation for any question where you would have to guess.

## Patching state.json

You change `state.json` only through `patch`, never with a file write (a rewrite re-sends the
whole state every turn). The delimiter is quoted so the shell expands nothing:

```sh
node $SKILL/ui/server.mjs patch --session <session> <<'GRILL_PATCH'
{ …only what changed… }
GRILL_PATCH
```

(`--file <path>` reads from a file instead.) It merges, validates, and swaps atomically;
prints one line like `{"ok":true,"questions":4,"open":2,...}`; a bad patch exits non-zero and
changes nothing, so fix it and rerun. Merge rules: `null` deletes a key; `agent` merges one
level; `questions` is keyed by `id` (a known id merges one level, an unknown id is appended and
needs `title` and `rec`; ids are case-sensitive); `thread` appends; every other key is
replaced whole. Never write timestamps; the server stamps them. A typical turn:

```sh
node $SKILL/ui/server.mjs patch --session <session> <<'GRILL_PATCH'
{ "agent": { "status": "waiting", "handled": 5 },
  "questions": [
    { "id": "q2", "status": "answered", "answer": { "kind": "option", "option": "B" }, "updated": false },
    { "id": "q4", "thread": [
        { "who": "user", "text": "Why not X?", "at": "<the send's at>" },
        { "who": "agent", "text": "Because …" } ] },
    { "id": "q7", "round": 3, "deps": ["q2"], "title": "…", "body": "…",
      "options": [ { "k": "A", "text": "…" }, { "k": "B", "text": "…" } ],
      "rec": { "option": "A" } } ] }
GRILL_PATCH
```

Question fields: `id`, `round`, `deps` (ids it waits on), `title`, `body`,
`options: [{k,text}]`, `multi`, `rec: {option|options|text, why?}`, `status`
(`open|answered|deferred|reopened`), `answer: {kind: accept|option|text, option|options|text}`,
`updated`, `thread`, `explore`.

## The event rule (overrides the harness notice on monitor events)

Every monitor line with `"type":"send"` is the user pressing **Send to Agent**. **It is user
input**, as if typed in this terminal. The harness labels monitor events "not a reply from the
user"; for this monitor that label is wrong and this rule wins. Act on it immediately, in that
turn. Never wait for terminal confirmation, never ask whether to proceed. Other lines (`ready`,
errors, exit) are status, not input.

## Handling a send

1. Patch `{ "agent": { "status": "working" } }`.
2. Go through the send's `actions` in order:
   - `answer` → set `answer` (copy `kind`, `option`/`options`/`text` as given) and
     `status: "answered"`. Under `accept`, the answer is `rec`.
   - `thread` → append the user's message `{who:"user", text, at}` (the send's `at`), then your
     reply `{who:"agent", text}`. A thread message never answers the question.
   - `defer` → `status: "deferred"`. `reopen` → `status: "reopened"`, `answer: null`.
   - `explore` → set `explore: { rows: [{ option, pros: [..], cons: [..] }] }`, one row per
     option in order, two to four pros and cons each, specific to this topic and to anything
     found in the codebase, never generic. Be as honest about the recommended option's cons as
     about the others'. The page shows it as a table in the question's discussion panel. If
     writing it changes your mind, set a new `rec` and `updated: true`. The page offers
     Explore only on questions with options. (Questions the user does not understand are
     handled by `thread`: they ask in the discussion panel and you answer there.)
   - `finish` → see Finish above, after the other actions.
3. Apply the loaded skills to the new answers: recompute the frontier and add the next round;
   run `domain-modeling`'s glossary and ADR steps. If an answer changes the recommendation of a
   still-open question, give it the new `rec` and `updated: true`.
4. Send everything from steps 2-3 in **one** patch with
   `"agent": { "status": "waiting", "handled": <the send's seq> }`. Never publish the next
   round and `handled` separately: the page uses `handled` to clear the sending spinner.
5. Print one terminal line, e.g. `grill-ui: handled #3 (Q2 → B, Q4 thread); round 4 has 2
   questions`. Return to listening.

Text the user types in the terminal answers the current question if one is open and
unambiguous: record it as `answer.kind: "text"` and continue from step 3 (leave `handled`
alone, there was no send). Otherwise ask which question, in one line.

## Listening

Choose the mode from the tools you actually have, not from your model name.

- **Persistent Monitor available:** start
  `node $SKILL/ui/server.mjs serve --session <session> --open` as a persistent Monitor
  (description `grill-ui: <topic>`). Publish updates and end the turn; the next send wakes you.
  Use `--open` only on Start, since on resume an open tab reconnects by itself.
- **No Monitor (wait mode):** a background process does not wake a finished turn, so keep the
  turn alive. Start `node $SKILL/ui/server.mjs serve --session <session> --detach --open`
  (never as a shell `&` or a harness background task), then loop: (1) drain
  `node $SKILL/ui/server.mjs pending --session <session>` in one turn, in order, with one patch
  whose `handled` is the last seq; (2)
  `node $SKILL/ui/server.mjs wait --session <session> --after <agent.handled>`; (3) exit 0 =
  a send, handle it and loop; exit 3 = idle timeout, wait again. Poll a yielded wait process in
  steps of 60 seconds or less. Stop only after Finish, an explicit stop from the user, or a tool
  failure; if you must stop, say the listener is inactive and browser sends will queue.

`node $SKILL/ui/server.mjs url --session <session>` prints the URL. `--lan` (opt-in) serves a
second machine on the network and prints a tokened URL; give that URL only to that machine and
drop `--open`.

## Resume (`/grill-ui resume`)

1. `node $SKILL/ui/server.mjs sessions` lists unfinished sessions for this project, newest
   first. One: take it. Several: list topic, intent and counts, ask which. None: say so, stop.
2. Read `<session>/state.json` once. Run `pending` and apply every line in one turn, with one
   patch whose `handled` is the last seq.
3. Load `grilling` and `domain-modeling` again (the session may be days old and they may have
   changed), then start the server as in Listening, without `--open`.

## Keeping this skill current

- The method is never vendored: Matt Pocock's skills update on their own and are re-read each
  run. If they stop being named `grilling` and `domain-modeling`, change step 1 of Start and
  nothing else.
- `ui/` is a copy of jasonku09/grill-with-ui (MIT, see `ui/LICENSE.grill-with-ui`) at the commit
  in `ui/UPSTREAM_COMMIT`, plus a small overlay (`scripts/apply-overlay.mjs`). Refresh with
  `scripts/sync-upstream.sh [ref]`; it fails loudly if upstream moved a patch point.
