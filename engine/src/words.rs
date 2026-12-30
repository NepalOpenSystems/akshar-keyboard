//! Nepali words and which ones follow each other, read in place from `words.bin` (see `models/words.py`).

use std::fs::File;
use std::io::{Error, ErrorKind, Result};
use std::ops::Range;
use std::path::Path;

use memmap2::{Mmap, MmapOptions};

pub type Id = u16;

/// The log chance of a word that is not in the list.
pub const UNKNOWN: f32 = -19.0;

/// Words that begin many messages.
const OPENERS: [&str; 8] = ["म", "नमस्ते", "मेरो", "तपाईंलाई", "के", "हामी", "आज", "कति"];

/// Words that follow a context, as ranges into the file.
struct Followers {
    contexts: Range<usize>,
    starts: Range<usize>,
    left: Range<usize>,
    words: Range<usize>,
    shares: Range<usize>,
}

pub struct Words {
    file: Mmap,
    offsets: Range<usize>,
    text: Range<usize>,
    alone: Range<usize>,
    pairs: Followers,
    triples: Followers,
    pub start: Id,
    pub stop: Id,
}

/// The words that came just before, nearest last.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Context(pub Option<Id>, pub Option<Id>);

impl Context {
    pub fn then(self, word: Option<Id>) -> Self {
        Self(self.1, word)
    }
}

impl Words {
    /// The words are the part of the file from `start` that is `length` long, or all of it.
    pub fn open(path: &Path, start: u64, length: Option<u64>) -> Result<Self> {
        let mut map = MmapOptions::new();
        map.offset(start);
        if let Some(length) = length {
            map.len(usize::try_from(length).map_err(Error::other)?);
        }
        // SAFETY: the apps ship this file and never write to it.
        let file = unsafe { map.map(&File::open(path)?)? };
        let bad = || Error::new(ErrorKind::InvalidData, "not a word file");
        if file.get(..4) != Some(b"AKW1") || file.len() < 28 {
            return Err(bad());
        }
        let size = |i: usize| u32_at(&file, &(4..28), i) as usize;
        let mut at = 28;
        let mut take = |bytes: usize| {
            let range = at..at + bytes;
            at = range.end.next_multiple_of(4);
            range
        };
        let count = size(0);
        let offsets = take((count + 1) * 4);
        let text = take(size(1));
        let alone = take(count * 2);
        let mut followers = |contexts: usize, words: usize| Followers {
            contexts: take(contexts * 4),
            starts: take((contexts + 1) * 4),
            left: take(contexts * 2),
            words: take(words * 2),
            shares: take(words * 2),
        };
        let pairs = followers(size(2), size(3));
        let triples = followers(size(4), size(5));
        if at != file.len() {
            return Err(bad());
        }
        let mut words = Self { file, offsets, text, alone, pairs, triples, start: 0, stop: 0 };
        words.start = words.id("<s>").ok_or_else(bad)?;
        words.stop = words.id("</s>").ok_or_else(bad)?;
        Ok(words)
    }

    pub fn len(&self) -> usize {
        self.alone.len() / 2
    }

    pub fn text(&self, id: Id) -> &str {
        str::from_utf8(self.bytes(id as usize)).unwrap_or_default()
    }

    pub fn id(&self, word: &str) -> Option<Id> {
        let at = self.first_from(word.as_bytes());
        (at < self.len() && self.bytes(at) == word.as_bytes()).then_some(at as Id)
    }

    /// Every word that begins with these letters.
    pub fn beginning(&self, letters: &str) -> Range<usize> {
        let from = self.first_from(letters.as_bytes());
        let count = partition(self.len() - from, |i| self.bytes(from + i).starts_with(letters.as_bytes()));
        from..from + count
    }

    /// The context at the end of a text. A sentence end starts afresh.
    pub fn context(&self, before: &str) -> Context {
        let mut context = Context(Some(self.start), Some(self.start));
        let rest = before.rsplit(['।', '?', '!', '\n', '.']).next().unwrap_or_default();
        for word in rest.split(|c: char| !is_nepali_letter(c)).filter(|word| !word.is_empty()) {
            context = context.then(self.id(word));
        }
        context
    }

    /// The log chance of a word after a context.
    pub fn chance(&self, context: Context, word: Option<Id>) -> f32 {
        let Some(word) = word else { return UNKNOWN };
        let mut chance = share(self.u16(&self.alone, word as usize));
        for (table, at) in self.places(context).into_iter().rev().flatten() {
            let range = self.range(table, at);
            let found = partition(range.len(), |i| self.u16(&table.words, range.start + i) < word);
            let seen = range.start + found;
            let part = if seen < range.end && self.u16(&table.words, seen) == word {
                share(self.u16(&table.shares, seen))
            } else {
                0.0
            };
            chance = part + share(self.u16(&table.left, at)) * chance;
        }
        chance.max(f32::MIN_POSITIVE).ln().max(UNKNOWN)
    }

    /// The likeliest words after a context, best first.
    pub fn next(&self, context: Context, limit: usize) -> Vec<Id> {
        if context == Context(Some(self.start), Some(self.start)) {
            // The list comes from news, and people begin messages differently.
            return OPENERS.iter().filter_map(|word| self.id(word)).take(limit).collect();
        }
        let mut found: Vec<(f32, Id)> = Vec::new();
        for (table, at) in self.places(context).into_iter().flatten() {
            let range = self.range(table, at);
            let mut top: Vec<(u16, Id)> =
                range.map(|i| (self.u16(&table.shares, i), self.u16(&table.words, i))).collect();
            top.sort_unstable_by(|a, b| b.cmp(a));
            for (_, word) in top.into_iter().take(limit + 2) {
                let new = word != self.start && word != self.stop && found.iter().all(|x| x.1 != word);
                if new {
                    found.push((self.chance(context, Some(word)), word));
                }
            }
        }
        found.sort_by(|a, b| b.0.total_cmp(&a.0));
        found.truncate(limit);
        found.into_iter().map(|x| x.1).collect()
    }

    /// Where the triples and the pairs for a context are.
    fn places(&self, context: Context) -> [Option<(&Followers, usize)>; 2] {
        let find = |table: &Followers, key: u32| {
            let count = table.contexts.len() / 4;
            let at = partition(count, |i| self.u32(&table.contexts, i) < key);
            (at < count && self.u32(&table.contexts, at) == key).then_some(at)
        };
        let pair = context.1.and_then(|b| find(&self.pairs, u32::from(b)));
        let triple = context.0.zip(context.1);
        let triple = triple.and_then(|(a, b)| find(&self.triples, u32::from(a) << 16 | u32::from(b)));
        [triple.map(|at| (&self.triples, at)), pair.map(|at| (&self.pairs, at))]
    }

    fn range(&self, table: &Followers, at: usize) -> Range<usize> {
        self.u32(&table.starts, at) as usize..self.u32(&table.starts, at + 1) as usize
    }

    fn first_from(&self, word: &[u8]) -> usize {
        partition(self.len(), |i| self.bytes(i) < word)
    }

    fn bytes(&self, at: usize) -> &[u8] {
        let from = self.u32(&self.offsets, at) as usize;
        let to = self.u32(&self.offsets, at + 1) as usize;
        &self.file[self.text.clone()][from..to]
    }

    fn u16(&self, table: &Range<usize>, i: usize) -> u16 {
        let at = table.start + i * 2;
        u16::from_le_bytes([self.file[at], self.file[at + 1]])
    }

    fn u32(&self, table: &Range<usize>, i: usize) -> u32 {
        u32_at(&self.file, table, i)
    }
}

fn u32_at(file: &[u8], table: &Range<usize>, i: usize) -> u32 {
    let at = table.start + i * 4;
    u32::from_le_bytes([file[at], file[at + 1], file[at + 2], file[at + 3]])
}

/// A stored share, back as a number from 0 to 1.
fn share(stored: u16) -> f32 {
    if stored == 0 { 0.0 } else { (f32::from(stored - 1) / 65534.0 * 20.0 - 20.0).exp() }
}

/// How many of the first `count` positions pass, when all that pass come first.
fn partition(count: usize, passes: impl Fn(usize) -> bool) -> usize {
    let (mut low, mut high) = (0, count);
    while low < high {
        let middle = usize::midpoint(low, high);
        if passes(middle) { low = middle + 1 } else { high = middle }
    }
    low
}

pub fn is_nepali_letter(c: char) -> bool {
    matches!(c, '\u{900}'..='\u{963}' | '\u{970}'..='\u{97f}' | '\u{200c}' | '\u{200d}')
}
