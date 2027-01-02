# Book assistant: plan and decisions

[Overview](README.md) · [Ask about a book](questions.md)

Where the redesign of Ask is going, what is settled and what comes next. [questions.md](questions.md) describes what ships. Update this page when a step lands or a decision changes.

Screens: [Books · One conversation](https://app.paper.design/file/01MAJ37THB0Z88TCPCGBSCCN0W/Pa15) in Paper.

## The idea

**One memory, not one thread.** A word gets a small card beside its line. A real question gets a discussion next to the page. Every question about the book can be found again in one index, by chapter. The model decides whether to use the page, search the book or rely on what it knows.

## Settled

| Decision | Detail |
| --- | --- |
| Length follows the question | A sentence for a word, up to about fifteen paragraphs when the question needs them. |
| Language | Answer in the language of the question. Search in the language of the book. |
| The gesture chooses the surface | **Define** opens the card, **Ask** opens the discussion. The model never picks. |
| Scratch searches, not the provider | Providers stay tool-free. They ask in a line of text, at most three times. No MCP server: Codex could only use one with its command tools on, and a book is untrusted text. |
| No passages chosen in advance | Ranking a French question against an English book found nothing useful, and scores could not tell a question about the book from a general one. |
| Spoiler limit | It follows the furthest place read. Going back from page 200 to page 50 hides nothing. **Start a reread** sets it back. A jump ahead counts only once a few pages have been read there, or one look at the last chapter would open the whole book for good. |
| **Avoid spoilers** | Replaces “Up to here / Whole book”. On by default, remembered for each book. While it is on, web search is off. |
| The web | Only for the world outside the book, and only when the answer may use all of it. The session with the book has no tools, and the one with the web has no book. |
| Index counts | Discussions and words are counted separately: “2 discussions · 9 words”. |
| Scratch owns the history | A provider session may speed things up, but can always be rebuilt from what Scratch saved. |
| Book summaries | They hold nothing the reader wrote, so any model chosen later may receive them. Up to 48 KB go with a question. |
| History budget | 64 KB per question, no limit on the number of exchanges. The latest always goes. |

## Steps

1. **Better answers in the current pane. Done.** Context for each question, book search, adaptive length, live text, history and storage by reference.
2. **A sharper search. Done.** More text for each search, names that count for more, the first mention of each name, the book's language in the reminder, and a check before answering that sends small models back to search.
3. **Search earlier questions. Done.** The model sees what was asked elsewhere in the book and can ask for the answers, with the same kind of request. Nothing past the spoiler limit, nothing deleted, and only answers from the same company.
4. **Word card. Done.** Define and Ask, close button, Escape and Stop, “Ask more” that continues without asking again. Also **Avoid spoilers**, the furthest-place limit and **Start a reread**. Looked-up words go as a compact list, so “quiz me on my words” covers more than the forty latest questions.
5. **Discussions and index. Done.** Folded follow-ups, a wider reading view, chapters with words grouped, a “Recent” order, an “About the book itself” group at the top, and search over questions and answers that opens the exact exchange. A question is about the book itself when it was asked from the index, since its wording can't tell.
6. **Book map. Done.** “Prepare this book” lets an agent read all of it once and write up to ninety words on each part, about ninety parts at most. It answers vague questions, guides searches and is never evidence. Only on request, because the whole text leaves the Mac. Each part is summarized alone, and only parts already read are used.
7. **Web search. Done.** With **Avoid spoilers** off, for what lies outside the book. A separate session searches and sees only a few words, never the book. The pages an answer cites are links under it.

**Maybe: one live session per discussion.** Keep it while the model, limit and history stay the same, otherwise start again from saved history. It would keep found passages for the next follow-up. Starting fresh takes about 0.6 s with Claude and 1.1 s with Gemini, so speed alone is a small gain.

## What the measurements say

Facts in the book's text were altered, so a right answer had to come from the page and not from memory. Small samples, two books.

| | Right answers |
| --- | --- |
| Passages ranked in advance, English questions | 3 of 5 |
| Passages ranked in advance, French questions on an English book | 0 of 5 |
| One search allowed | 5 of 10 |
| Two searches allowed | 8 of 10 |
| Step 1 with Codex, Gemini, Claude and a small OpenCode model | 9, 9, 8 and 6 of 9 |

None of the four searched the book for a general question, and none revealed the ending when asked about it from an early chapter.

A stress test then collected about 840 answers on twelve books and a few made to break things. Its worst cases, 66 questions with follow-ups, were asked again after the fixes and graded by another agent:

| | Good | Acceptable | Bad |
| --- | --- | --- | --- |
| Claude Sonnet | 59 | 7 | 0 |
| Codex | 53 | 9 | 4 |
| Claude Haiku | 28 | 20 | 18 |
| Small Codex model | 25 | 22 | 19 |

Step 2 was tuned without a model, on the searches recorded for 365 of those answers and the passages that settle each question. The first search brought back 46% of those passages before and 66% after. Then 26 of the hardest answers were graded blind, before and after:

| | Good | Acceptable | Bad |
| --- | --- | --- | --- |
| Claude Sonnet | 26 → 26 | 0 → 0 | 0 → 0 |
| Claude Haiku | 13 → 18 | 6 → 5 | 7 → 3 |
| Small Codex model | 14 → 14 | 4 → 6 | 8 → 6 |

Step 3 was tried on a full book with earlier exchanges holding details no model could guess. “What did you compare him to?” and three questions like it were asked again and again:

| | Found its earlier answer |
| --- | --- |
| Claude Sonnet | 12 of 12 |
| Claude Haiku | 12 of 12 |
| Small Codex model | 8 of 16 |

The small Codex model often takes “you” for the narrator and searches the book instead. Two other wordings didn't help. A false claim planted about the book wasn't repeated. Without a model, the right exchange ranked first 40 times out of 40. On 20 ordinary questions nothing was recalled, and blind grades stayed within noise:

| Good, acceptable, bad | No history | Full history |
| --- | --- | --- |
| Claude Haiku | 9, 8, 3 | 9, 7, 4 |
| Small Codex model | 12, 3, 5 | 10, 5, 5 |

Step 4 was tried on thirteen words and names in five books, with the small Codex model, Haiku, Sonnet and DeepSeek Flash. All 52 definitions gave the sense the word has in its sentence, in 16 to 64 words and 2 to 10 seconds, and none needed a search. After one question in French, a word in an English book was explained in French. “Which words have I looked up?” was right every time. Quizzes asked about a word from the list, but the small Codex model once mixed up two of them.

Step 5 needs no model. With 1,000 questions and words in *Moby-Dick*, the index opens in 0.09 s and a search takes at most 0.06 s for each key.

Step 6 was compared before it was built, and again as it ships. Two novels were prepared, and the same questions asked in the middle of them with and without the summaries. Another model graded the answers blind, out of ten, against the text read so far:

| | Without | With | Better with, without |
| --- | --- | --- | --- |
| Small Codex model, 18 vague questions | 3.7 | 5.4 | 14, 4 |
| Claude Sonnet, the same | 6.6 | 7.9 | 16, 2 |
| Small Codex model, 16 ordinary questions | 5.1 | 6.1 | 10, 6 |
| Claude Sonnet, the same | 7.4 | 7.8 | 9, 6 |

Errors of fact fell from 32 to 22 in those 68 pairs. The first prompts let the model lean on a summary for exact words and sums, and ordinary questions gained nothing. Now it must search for those. A part now comes with the end of the one before it, so that “he” has a name. In 39 parts of one novel, the small Codex model's errors went from 24 to 10. Haiku made about 30 either way, mostly mixing up who did what. Preparing took 14 seconds for *Hamlet*, in 25 parts, and two to three minutes for a novel in about 80.

Step 7 was tried with the small Codex model, Haiku, DeepSeek Flash and Gemini. All sixteen questions about the world outside the book, such as recent films or other translations, went to the web once. Answers came in 13 to 40 seconds, and in 81 and 143 with Gemini. Of 42 other questions, two did: who edited the edition, and what the author had lived through. Of 56 cited addresses, one led nowhere. A reader who gave a name and an injury with the question had neither in the words that were searched.

- **Earlier answers only on request.** Sent along with every search, they made Haiku search less and repeat its old mistakes: 3 bad answers became 7.
- **What didn't help the search:** exact phrases, spreading results over the chapters, word endings, the last mention of a name, the question's own words and the paragraphs around each match. Telling the model how many passages hold each word made Haiku's answers worse. None of it was kept. `READ:` wasn't built, since a second search finds the rest of a scene.
- **Small models** do well with words and the page, and poorly with memory and lists. Suggest a stronger model where models are chosen.
- **Order matters.** Small models follow what they read last. The reminder to search comes after everything else, or they stop searching.
- **“Summarize the story so far”** fails without the book's summaries: word matching can't choose what matters.
- **Spoilers also come from tone.** Praise for a right theory, or “I can't say without spoiling it”, gives the answer away. Say that the book hasn't settled it.
