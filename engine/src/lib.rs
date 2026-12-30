//! What both Akshar keyboards share: Nepali typing, next words, spelling and the words of speech.

mod sounds;
mod speech;
mod spelling;
mod typing;
mod words;

use std::path::Path;
use std::sync::{Arc, Mutex, PoisonError};

use speech::{Ears, Reader};
pub use spelling::Fix;
pub use typing::Guess;
use typing::Index;
use words::Words;

uniffi::setup_scaffolding!();

#[derive(Debug, uniffi::Error)]
pub enum OpenError {
    Unreadable { reason: String },
}

impl std::fmt::Display for OpenError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        let Self::Unreadable { reason } = self;
        f.write_str(reason)
    }
}

impl std::error::Error for OpenError {}

impl From<std::io::Error> for OpenError {
    fn from(error: std::io::Error) -> Self {
        Self::Unreadable { reason: error.to_string() }
    }
}

/// Opens in the background. After that, each call is quick enough for every key press.
#[derive(uniffi::Object)]
pub struct Engine {
    words: Words,
    index: Index,
}

#[uniffi::export]
impl Engine {
    /// `path` is `words.bin`, or a file that holds it from `start` for `length` bytes, such as an app package.
    #[uniffi::constructor(default(start = 0, length = None))]
    pub fn new(path: String, start: u64, length: Option<u64>) -> Result<Self, OpenError> {
        let words = Words::open(Path::new(&path), start, length)?;
        let index = Index::new(&words);
        Ok(Self { words, index })
    }

    /// Nepali words for English letters, or the ends of a word begun in Nepali. `before` is the text up to it.
    pub fn convert(&self, before: String, typed: String, guesses: Vec<Guess>, limit: u32) -> Vec<String> {
        let context = self.words.context(&before);
        if typed.chars().next().is_some_and(words::is_nepali_letter) {
            return typing::finish(&self.words, context, &typed, limit as usize);
        }
        typing::convert(&self.words, &self.index, context, &typed, &guesses, limit as usize)
    }

    /// Words that may come next.
    pub fn next(&self, before: String, limit: u32) -> Vec<String> {
        let next = self.words.next(self.words.context(&before), limit as usize);
        next.into_iter().map(|word| self.words.text(word).to_owned()).collect()
    }

    /// Wrong spellings in a text, in order.
    pub fn check(&self, text: String) -> Vec<Fix> {
        spelling::check(&text)
    }

    /// The text of a whole recording. `scores` has the larger model's answer to each grid that `prepare` gave, and
    /// `pieces` is what `recording_pieces.txt` holds. Silence comes after the last piece.
    pub fn write(&self, scores: Vec<Vec<f32>>, pieces: String) -> String {
        let mut pieces: Vec<String> = pieces.lines().map(str::to_owned).collect();
        let silence = pieces.len();
        pieces.push(String::new());
        let mut reader = Reader::new(pieces, silence, speech::WHOLE, &self.words);
        for scores in scores {
            reader.read(&self.words, &scores);
        }
        speech::tidy(&reader.finish(&self.words))
    }
}

/// Turns a whole recording, at 16 kHz and from -1 to 1, into grids of 80 bands for the larger speech model. A long
/// recording is cut where it is quiet.
#[uniffi::export]
pub fn prepare(sound: Vec<f32>) -> Vec<Vec<f32>> {
    speech::prepare(&sound)
}

/// Follows one stretch of speech. The app runs the model between `hear` and `read`.
#[derive(uniffi::Object)]
pub struct Listener {
    engine: Arc<Engine>,
    ears: Mutex<Ears>,
    reader: Mutex<Reader>,
}

#[uniffi::export]
impl Listener {
    /// `norm` and `pieces` are what `speech_norm.bin` and `speech_pieces.txt` hold.
    #[uniffi::constructor]
    pub fn new(engine: Arc<Engine>, norm: &[u8], pieces: String) -> Self {
        let norm = norm.as_chunks().0.iter().map(|bytes| f32::from_le_bytes(*bytes)).collect();
        let pieces = pieces.lines().map(str::to_owned).collect();
        let reader = Reader::new(pieces, 0, speech::LIVE, &engine.words);
        Self { engine, ears: Mutex::new(Ears::new(norm)), reader: Mutex::new(reader) }
    }

    /// Takes sound at 16 kHz, from -1 to 1. Gives each block that is ready for the model.
    pub fn hear(&self, samples: Vec<f32>) -> Vec<Vec<f32>> {
        lock(&self.ears).hear(&samples)
    }

    /// The last block, once the speaker has stopped.
    pub fn finish(&self) -> Vec<Vec<f32>> {
        lock(&self.ears).finish()
    }

    /// Takes the model's scores for a block, and gives the text so far.
    pub fn read(&self, scores: Vec<f32>) -> String {
        let mut reader = lock(&self.reader);
        reader.read(&self.engine.words, &scores);
        reader.text()
    }

    /// The final text.
    pub fn text(&self) -> String {
        lock(&self.reader).finish(&self.engine.words)
    }
}

fn lock<T>(mutex: &Mutex<T>) -> std::sync::MutexGuard<'_, T> {
    mutex.lock().unwrap_or_else(PoisonError::into_inner)
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Made by `models/make.py`.
    fn engine() -> Engine {
        Engine::new(concat!(env!("CARGO_MANIFEST_DIR"), "/../models/out/words.bin").to_owned(), 0, None)
            .expect("make the models first")
    }

    #[test]
    fn everyday_sentences_come_out_right() {
        let engine = engine();
        let (mut first, mut near, mut all) = (0, 0, 0);
        for line in include_str!("../../models/sentences.txt").lines() {
            let (typed, meant) = line.split_once('\t').expect("a tab");
            let mut before = String::new();
            for (typed, meant) in typed.split(' ').zip(meant.split(' ')) {
                let words = engine.convert(before.clone(), typed.to_owned(), vec![], 5);
                first += u32::from(words.first().is_some_and(|word| word == meant));
                near += u32::from(words.iter().take(3).any(|word| word == meant));
                all += 1;
                before = before + meant + " ";
            }
        }
        assert!(first * 100 >= all * 85, "{first} of {all} came first");
        assert!(near * 100 >= all * 94, "{near} of {all} were in the first three");
    }

    #[test]
    fn a_good_guess_stays_in_sight() {
        let guess = Guess { text: "निरोज".to_owned(), score: -0.5 };
        let words = engine().convert(String::new(), "niroj".to_owned(), vec![guess], 5);
        assert!(words.iter().take(3).any(|word| word == "निरोज"));
    }

    #[test]
    fn next_words_follow_the_sentence() {
        let engine = engine();
        assert!(engine.next("तपाईंलाई कस्तो ".to_owned(), 5).contains(&"छ".to_owned()));
        assert_eq!(engine.next(String::new(), 1), ["म"]);
        assert_eq!(engine.next("राम्रो छ। ".to_owned(), 1), ["म"]);
    }

    #[test]
    fn begun_nepali_words_are_finished() {
        assert_eq!(engine().convert(String::new(), "नेप".to_owned(), vec![], 1), ["नेपाल"]);
    }
}
