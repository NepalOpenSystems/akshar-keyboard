//! Turns English letters into Nepali words, best first, using the words before them.

use crate::sounds::{self, Sounds, distance};
use crate::spelling;
use crate::words::{Context, Id, Words};

/// What one step of `sounds::distance` costs, in log chance.
const MISFIT: f32 = 1.6;
/// The cost of a word that needs more letters, and of each letter it needs.
const UNFINISHED: (f32, f32) = (2.5, 0.7);
/// How much a model's own score counts.
const GUESS: f32 = 1.0;

/// A Nepali spelling from the conversion model, with its log chance.
#[derive(Clone, Debug, uniffi::Record)]
pub struct Guess {
    pub text: String,
    pub score: f32,
}

/// Every word by its sounds.
pub struct Index {
    keys: Vec<u8>,
    entries: Vec<Entry>,
}

struct Entry {
    from: u32,
    size: u8,
    clear: bool,
    word: Id,
}

impl Index {
    pub fn new(words: &Words) -> Self {
        let mut keys = Vec::new();
        let mut entries = Vec::new();
        for word in 0..words.len() as u32 {
            let word = word as Id;
            if word == words.start || word == words.stop {
                continue;
            }
            let full = sounds::nepali(words.text(word), false).key();
            let clear = sounds::nepali(words.text(word), true).key();
            let both = [(&full, false), (&clear, true)];
            for (key, clear) in both.into_iter().take(if full == clear { 1 } else { 2 }) {
                entries.push(Entry { from: keys.len() as u32, size: key.len() as u8, clear, word });
                keys.extend_from_slice(key);
            }
        }
        let mut index = Self { keys, entries: Vec::new() };
        entries.sort_unstable_by(|a, b| index.key(a).cmp(index.key(b)));
        index.entries = entries;
        index
    }

    fn key(&self, entry: &Entry) -> &[u8] {
        &self.keys[entry.from as usize..][..entry.size as usize]
    }

    fn beginning(&self, key: &[u8]) -> &[Entry] {
        let from = self.entries.partition_point(|entry| self.key(entry) < key);
        let count = self.entries[from..].partition_point(|entry| self.key(entry).starts_with(key));
        &self.entries[from..from + count]
    }
}

struct Found {
    score: f32,
    /// Whether every letter of the word was typed.
    whole: bool,
    text: String,
}

/// Words for typed English letters. Good guesses from the model are never pushed out of sight.
pub fn convert(
    words: &Words,
    index: &Index,
    context: Context,
    typed: &str,
    guesses: &[Guess],
    limit: usize,
) -> Vec<String> {
    let mut found: Vec<Found> = Vec::new();
    let mut add = |score: f32, whole: bool, text: &str| match found.iter_mut().find(|x| x.text == text) {
        Some(known) => {
            known.score = known.score.max(score);
            known.whole |= whole;
        }
        None => found.push(Found { score, whole, text: text.to_owned() }),
    };
    if let Some(typed) = sounds::typed(typed).filter(|typed| !typed.0.is_empty()) {
        for (score, whole, word) in fitting(words, index, context, &typed, limit) {
            add(score, whole, words.text(word));
        }
    }
    for guess in guesses {
        add(words.chance(context, words.id(&guess.text)) + guess.score * GUESS, true, &guess.text);
    }
    found.sort_by(|a, b| b.score.total_cmp(&a.score));
    // The first word is written when a word ends, so it must not hold more than was typed.
    if let Some(at) = found.iter().position(|x| x.whole) {
        found[..=at].rotate_right(1);
    }
    if let Some(guess) = guesses.first()
        && let Some(at) = found.iter().position(|x| x.text == guess.text)
        && at > 2
    {
        found[2..=at].rotate_right(1);
    }
    let mut best: Vec<String> = Vec::new();
    for Found { text, .. } in found {
        let text = spelling::correct(text);
        if !best.contains(&text) {
            best.push(text);
        }
        if best.len() == limit {
            break;
        }
    }
    best
}

fn fitting(
    words: &Words,
    index: &Index,
    context: Context,
    typed: &Sounds,
    limit: usize,
) -> Vec<(f32, bool, Id)> {
    let key = typed.key();
    let mut best: Vec<(f32, bool, Id)> = Vec::new();
    for entry in index.beginning(&key) {
        let more = entry.size as usize - key.len();
        let cost = if more == 0 { 0.0 } else { UNFINISHED.0 + UNFINISHED.1 * more as f32 };
        // Being common can only do so much, so skip the slow part for words that cannot win.
        let alone = words.chance(Context(None, None), Some(entry.word)) - cost;
        if best.len() == limit * 4 && alone + 6.0 < best[best.len() - 1].0 {
            continue;
        }
        let sounds = sounds::nepali(words.text(entry.word), entry.clear);
        let score = words.chance(context, Some(entry.word)) - cost - MISFIT * distance(typed, &sounds);
        if let Some(known) = best.iter().position(|x| x.2 == entry.word) {
            if best[known].0 >= score {
                continue;
            }
            best.remove(known);
        }
        let at = best.partition_point(|x| x.0 >= score);
        best.insert(at, (score, more == 0, entry.word));
        best.truncate(limit * 4);
    }
    // Some of these turn into each other once their spelling is put right.
    best.truncate(limit * 2);
    best
}

/// Words that finish what was begun in Nepali letters, best first.
pub fn finish(words: &Words, context: Context, begun: &str, limit: usize) -> Vec<String> {
    let mut found: Vec<(f32, Id)> = words
        .beginning(begun)
        .map(|word| word as Id)
        .map(|word| (words.chance(context, Some(word)), word))
        .collect();
    found.sort_unstable_by(|a, b| b.0.total_cmp(&a.0));
    found.into_iter().take(limit).map(|x| words.text(x.1).to_owned()).collect()
}
