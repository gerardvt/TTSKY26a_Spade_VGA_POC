# Elm Wordle (free-fill grid)

A Wordle clone written in Elm, with one deliberate twist on the standard
rules: the active guess row is **not** typed left-to-right. Every cell in
the row can be selected and filled independently, in any order.

## How it differs from normal Wordle

- Click any cell in the active row (or use the Left/Right arrow keys) to
  select it.
- Typing a letter fills the **selected** cell, not necessarily the next
  empty one — so you can jump around and place letters wherever you like.
- After typing, the selection auto-advances to the next empty cell in the
  row, so filling left-to-right still works exactly like normal Wordle if
  you want it to.
- Backspace clears the selected cell; if it's already empty, Backspace
  moves the selection back one cell and clears that one instead.
- Press Enter (or click ENTER) once all 5 cells are filled to submit the
  guess. Guesses must be real words from the built-in word list.

Everything else matches standard Wordle: 6 guesses, duplicate-letter
scoring (green/yellow/gray) computed with the standard two-pass algorithm,
and an on-screen keyboard that tracks the best result seen for each
letter.

## Running it

```sh
npm install -g elm
cd elm-wordle
elm make src/Main.elm --output=elm.js
```

Then open `index.html` in a browser (it loads `elm.js`). Or, for a dev
loop with auto-reload:

```sh
elm reactor
```

and visit `http://localhost:8000/src/Main.elm`.

## Project layout

- `src/Main.elm` — model, update, view, keyboard handling, and the
  win/lose scoring logic.
- `src/Words.elm` — the word list (valid answers + extra accepted
  guesses).
- `elm.json` — standard Elm application manifest.
