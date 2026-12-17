---
title: "The Unwind #3: Who checks the code"
description: "A week of reading about TLA+, Lean and property-based testing, and what's left for us when code gets cheap to write."
date: 2026-12-17T00:00:00Z
publishDate: 2026-12-17T00:00:00Z
aiAssisted:
  - draft
---

On 1 December I highlighted 221 passages, nearly all of them circling
one question: if agents write most of the code, who checks it? TLA+,
Lean, property-based testing, mutation testing.

It was R&D week, and I spent it on verification and validation. Most
of my coding is agentic now, and reviewing it keeps getting harder. I
need stronger checks than reading the diff.

## Reading

The optimistic case comes from Leonardo de Moura, who created Lean. In
[When AI Writes the World's Software, Who Verifies It?](https://leodemoura.github.io/blog/2026/02/28/when-ai-writes-the-worlds-software.html)
he argues that "verification, testing, and specification have always
been the bottleneck, not implementation," and that testing and proof do
different jobs: "testing provides confidence. Proof provides a
guarantee." His shortcut: "an inefficient program that is obviously
correct can serve as its own specification." You and the model write
the slow, obvious version, the model writes the fast one, and a small
trusted kernel checks that the two are equivalent. Martin Kleppmann
makes the same bet in
[Prediction: AI will make formal verification go mainstream](https://martin.kleppmann.com/2025/12/08/ai-formal-verification.html):
LLMs are getting good at writing proof scripts as well as
implementation code. De Moura has an interest in the answer, and he
says so.

Hillel Wayne's
[What TLA+ can and can't check](https://buttondown.com/hillelwayne/archive/what-tla-can-and-cant-check/)
pulls in the other direction. "If you don't know how to represent your
property as a logical formula, then TLA+ can't help you. Nor can any
formal method." TLA+ can't express a property over two steps, like
delete followed by undo, or one that compares two behaviors, like
energy-saving mode always using less power than normal mode. Alperen
Keles, in [Verifiability is the limit](https://alperenkeles.com/posts/verifiability-is-the-limit/),
says it more bluntly: LLMs can take over writing code, but "the
verification process cannot be offloaded, only pushed up to a different
layer."

I liked the ideas behind Keles's post. The approach makes checking
cheaper, and I tried [Ephyra](https://github.com/datadog-labs/ephyra): it works wonders
for the uninitiated. Yes, verification is the job. Runtime checks in
production, tests, or plain checking of the sheer volume of output we
produce: whichever form it takes, verification is the job.

Luke Okraszewski's
[Property Based Thinking](https://goteleport.com/blog/property-based-thinking/)
on the Teleport blog is the practical one. It splits properties into
two kinds: formal properties describe how the whole system behaves
over time, and PBT properties describe how a function's input relates
to its output. He walks through invariants, postconditions,
metamorphic, inductive and model-based properties, using Go examples
like a hand-rolled `sync.Mutex`. His conclusion: "tooling is not the
challenging part of thinking in properties." He also argues you should
pick the properties at design time, because retrofitting them onto an
existing system is much harder.

Then there's the Go angle. Hillel's older
[Finding Goroutine Bugs with TLA+](https://www.hillelwayne.com/post/tla-golang/)
models a 20-line Go deadlock in PlusCal: "about 75 lines of
specification to test 20 lines of Go code," with over half of it
channel logic that can be reused. He ends by suggesting Spin might fit
Go channels better than TLA+. A. Jesse Jiryu Davis's
[Intro to TLA+ for the LLM Era](https://emptysqua.re/blog/intro-to-tla-plus-for-the-llm-era/)
deals with the usual first objection, that the syntax is hostile:
"frontier LLMs can generate TLA+ easily," but it's still your job to
define what "correct" means.

I haven't tried any of this on real Go code yet. I am building a tool
that combines several of these, though.

Two of the most-highlighted pieces in the pile are from my employer's
engineering blog.
[Ephyra](https://www.datadoghq.com/blog/ai/agentic-property-based-testing-with-ephyra/)
is an open source property-based testing library: engineers define the
properties and coding agents improve the generators. It surfaced "a
24-year-old memory-safety bug in OCaml, a 21-year-old exponential
parsing bug in PostgreSQL, and a 13-year-old database corruption in
SQLite."
[FETCh](https://www.datadoghq.com/blog/engineering/continuous-formal-spec-validation/)
turns TLA+ specs into runtime monitors that read production telemetry,
to answer "how do you know when a specification has drifted away from
the system it was meant to describe?"

## Building

Most of the building since [issue #2](https://kakkoyun.me/newsletter/the-unwind/issue-002/)
went into the site and the stage. In October I cross-posted
[Hooking into the Go Toolchain](https://kakkoyun.me/posts/hooking-into-the-go-toolchain/),
which covers what `go build -toolexec` lets you time, rewrite and
instrument. I also wrote
[Parkinson's Law in Reverse](https://kakkoyun.me/posts/parkinsons-law-in-reverse/), about
running a garbage collector over my own work before a team change. The
Go benchmarks and Go instrumentation article sets went live on
5 October and are now
[reference notes](https://kakkoyun.me/notes/resources/documentation/go/benchmarks/quickstart).

In early November I gave both talks at GoLab in Bologna:
[Instrument Go Without Changing a Single Line](https://kakkoyun.me/talks/instrument-go-without-changing-a-single-line-golab-2026/)
and
[Why Your Go Benchmarks Are Lying](https://kakkoyun.me/talks/why-your-go-benchmarks-are-lying-golab-2026/).
GoLab was amazing, and I don't know why I skipped it in earlier years.
My one sadness is that the talks weren't recorded, and I gave two of
them. The slides and speaker notes on the talk pages will have to do.

Around the end of November the site picked up an ADHD-friendly reading
surface: TL;DR boxes, a reading-progress bar, highlighter marks, and a
CI readability gate that blocks posts that are hard to skim. Thirteen
older posts got TL;DRs and splits to get out of the readability
baseline. It's the practical follow-up to
[the ADHD post](https://kakkoyun.me/posts/adhd-new-world/).

## Quoted

> We didn't skip the hard work, we did the hard work in a different
> place.

From Hugo Venturini's
[Treat Agent Output Like Compiler Output](https://skiplabs.io/blog/codegen_as_compiler),
on why nobody reviews compiled binaries, and what it would take to earn
the same trust in agent output.

Compilers are deterministic and battle-tested. Sorry, but it will take
me ages to trust agent output at that level. As an industry we have a
long way to go. I think we'll get there someday, but like a compiler's
optimization passes, we might need several passes over the raw output
first. Agents don't produce simple solutions.

## Loose ends

Jaana Dogan's [Systems research is the job](https://rakyll.org/systems-research/)
says "we're back in a period where everything has to be built again."
Joshua Barretto's
[The importance of understanding what the fuck is going on](https://blog.jsbarretto.com/post/understanding)
is about not sliding into mysticism with a large codebase. David
MacIver's [Hypothesis, Antithesis, synthesis](https://antithesis.com/blog/2026/hegel/)
introduces Hegel, Hypothesis-quality property-based testing for other
languages, with a Go version promised. Anthropic's
[Finding bugs across the Python ecosystem with Claude and property-based testing](https://www.anthropic.com/research/property-based-testing)
walks through an agent reading the code, proposing properties, and
then asking itself whether a failure is a real bug. And Shraddha
Agrawal's
[Cgo's pointer check is all over the place](https://theconsensus.dev/p/2026/11/15/cgos-pointer-check.html)
is the Go-shaped, concrete one: when cgo can't rule out a nested
pointer, it adds a runtime check.
