# Getting around the reader

[Overview](README.md) · [Reader contract](reader.md) · [Questions](questions.md)

Every place in the reader, every way in and out of it, and the rules they share. `tools/test-reader` checks them in its `around` and `back` parts.

## Rules

**One ladder.** Full page, beside the page, page. Escape goes down exactly one step and never closes two things. It starts with what has the keyboard: on the page, a selection goes before the margin does. A click on the page also closes one thing at a time.

**The margin stays as it was left.** It holds a discussion, the questions, a note or the Notebook. Its button hides it and shows it again, with the same thing at the same line. **All questions** and **All notes** are one step further. This lasts while the book is open. A note finished with ⌘↩ is done, so its button goes to the Notebook.

**A glance gives the margin back.** Aa and footnotes open over it. Find and Marks take its place, and Contents takes the page too, so the margin waits for them. Closing any of them uncovers what was there, with the caret where it was, even if an answer arrived meanwhile. The margin's own button does the same. Only an open Aa or footnote goes first. When the keyboard comes back like this, the next key never removes anything: selected text keeps only its caret, and a button that deletes gives way to its row, its text or its panel.

**The page and the margin move apart.** Back moves the book and nothing else. From a full page it also shows the book beside the margin, since nothing could be seen to move otherwise. There are two exceptions, where the visit itself had to move the margin: a narrow window that closed it, and a full page that gave way to the book. Back then returns both, at the same line. Once the reader has opened or closed something else there, it stays as they left it. ⌘] goes forward until the next visit, and closes a sheet over the page as the visit did.

**Back restores the saved place too.** Each step remembers whether the reader was reading there or only looking. Going back to a look keeps the place saved before it, so neither the bookmark nor the spoiler limit moves.

**One way up, in one place.** At most one back arrow is on screen and it says where it goes. Beside the page it leads to the Scratch note, by its title, and the margin has **All questions** or **All notes** as plain words. On a full page the book's tools leave, the arrow goes up inside the margin, and **Show the page** is at the right, where **Full page** was. × closes the margin and nothing else, so a full page has none.

**Keys go to what has the keyboard.** ⌘[, ⌘], ⌘G, ⌘D and the size keys work while writing. F6 goes around the page, the margin and the Scratch note. Page Up and Page Down turn the page from an empty field and scroll an answer that has the keyboard. On a full page they read the margin, and in Contents they read the list. No key turns a page that can't be seen.

**Contents is a page of the book.** It is written on the sheet, in line with the text. Each chapter has a bar for its length, filled where it was read, and the pages it takes. The chapter being read has the theme's color, a tick at the place, and the pages left. Notes and questions stand in the margin beside their chapter, or under it in a narrow window. Two show, and the rest unroll. Choosing one goes to its passage and opens it there. Scroll has no pages to count, so it shows the bars alone.

**Find keeps the word in one column.** Each match is one line of the book with its words on both sides. The field and the count stay above the list, and the page stays in view, so each step is seen in its place.

**Lists keep their place.** Every list opens at this chapter, takes ↑ and ↓, and stays put after opening, returning or removing.

**A narrow window gives the page back.** Under about 1,070 points at the default text width, a panel covers part of the page. A visit closes it and Back reopens it. Find moves its field to the footer's place instead and steps through the matches there.

**Removing offers Undo** in the row that went, for as long as the list is open. A note deleted from its own card leaves the same line in its place. ⌘Z works after that too.

**The progress bar visits.** Like Find, it keeps the saved place until a page is turned there.

## Places

The book is always underneath.

| Place | Ways in | Ways out |
| --- | --- | --- |
| **Books** (shelf) | Open a book from Scratch | A book, Escape, the arrow |
| **Page** | A book, or closing anything | The arrow closes the window |
| **Contents** | Toolbar, chapter name above the text | A choice, ×, Escape, the button again |
| **Find**, **Marks** | ⌘F, toolbar, tabs | ×, Escape, the button again. Marks goes by the Contents button |
| **Aa** | Toolbar | ×, Escape, the button again |
| **Footnote** | Its number in the text | ×, Escape, a click on the page, **Go to footnote** |
| **Word card** | **Define**, ⇧⌘J | ×, Escape, a click on the page, a page turn, **Ask more** |
| **Figure** | A click | ×, Escape, a click outside |
| **Notebook** | Toolbar, a count in the margin, **All notes** | ×, Escape, the button again |
| **Note** | **Note**, typing over a selection, its pin, the Notebook | ×, Escape, ⌘↩, **All notes** |
| **Questions** (list) | Toolbar, **All questions** | ×, Escape, the button again |
| **Discussion** | **Ask**, ⌘J, the list, **Ask more** | ×, Escape, the button again, **All questions** |
| **Full page** | **Full page** in the margin | **Show the page**, Escape |
| **Model**, **Prepare this book** | The model's name, the list, ⋯ | A choice, Escape and the way up go back one step. × closes the margin |

## Moves within the book

| Move | Is it a visit? |
| --- | --- |
| Turn a page | No, it is reading |
| Find, a mark, a note's passage, a cited passage, a link, the progress bar | Yes. The saved place waits until a page is turned there |
| Contents | No. The new place is saved at once. Only the start of the chapter being read is a visit, so the place in it stays saved |

Every one of them but a page turn can be undone with **Back to [chapter]** in the footer for ten turns, with the first words of the page that was left and nothing from below it, and with ⌘[ for good. Steps through one search, one list of marks or one discussion's passages share a single way back. A new search or another discussion starts its own.

## Keys

| Key | Page | Writing field | Lists |
| --- | --- | --- | --- |
| Escape | Clears the selection, or takes one step down | One step down | One step down |
| ← → | Turn in Pages | Move the caret | In Contents, go between a chapter and what was left in it. In a narrow window ↑ and ↓ go through both |
| ↑ ↓ | Scroll in Scroll | Move the caret | Move from row to row |
| Page Up, Page Down | Turn | Turn when it is empty | Scroll the list |
| Space | Turn | Type | Press the row |
| ⌘[, ⌘] | Back, forward | The same | The same |
| ⌘F, ⌘G | Find, next match | The same | The same |
| ⌘D, ⌘+ ⌘− ⌘0 | Bookmark, size | The same | The same |
| ⌘J | Ask, or return to the open question | The same | The same |
| F6 | The margin, then the Scratch note | The Scratch note | The Scratch note |
| ⌘Z | Puts back what was removed | Undoes typing | Puts back what was removed |

## Still to come

- **Small choices stay small.** Choosing a model still replaces the whole discussion. It becomes a menu on the model's name: the current model, recent ones and favorites once each, one line per model, then **All models** with a search field in the same menu.
- **One question field.** With a field at the foot of the list that says what it asks about, **New question** is not needed.
- **Other books.** Changing books still means closing this one.
