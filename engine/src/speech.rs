//! The two sides of the speech model: sound to features, and letter scores to words.

use std::collections::HashMap;
use std::f32::consts::PI;
use std::sync::Arc;

use realfft::num_complex::Complex;
use realfft::{RealFftPlanner, RealToComplex};

use crate::words::{Context, Words};

const RATE: f32 = 16000.0;
const WINDOW: usize = 400;
const HOP: usize = 160;
const MELS: usize = 80;
/// How many frames, of 10 ms each, the model hears at once.
const FRAMES: usize = 32;

/// Sound to what the model hears. Each frame uses only the past, so nothing waits.
pub struct Ears {
    fft: Arc<dyn RealToComplex<f32>>,
    hann: Vec<f32>,
    /// For each band, its first frequency and the weight of each one from there.
    bands: Vec<(usize, Vec<f32>)>,
    norm: Vec<f32>,
    waiting: Vec<f32>,
    frames: Vec<f32>,
}

impl Ears {
    /// `norm` holds the usual level of each band, then how much each varies.
    pub fn new(norm: Vec<f32>) -> Self {
        assert_eq!(norm.len(), MELS * 2);
        Self {
            fft: RealFftPlanner::new().plan_fft_forward(WINDOW),
            hann: (0..WINDOW).map(|i| 0.5 - 0.5 * (2.0 * PI * i as f32 / WINDOW as f32).cos()).collect(),
            bands: bands(),
            norm,
            waiting: vec![0.0; WINDOW - HOP],
            frames: Vec::new(),
        }
    }

    /// Takes sound at 16 kHz from -1 to 1, and gives the blocks that are ready for the model.
    pub fn hear(&mut self, samples: &[f32]) -> Vec<Vec<f32>> {
        self.waiting.extend_from_slice(samples);
        let mut spectrum = self.fft.make_output_vec();
        let mut at = 0;
        while self.waiting.len() - at >= WINDOW {
            let mut frame: Vec<f32> =
                self.waiting[at..at + WINDOW].iter().zip(&self.hann).map(|(x, w)| x * w).collect();
            self.fft.process(&mut frame, &mut spectrum).expect("the sizes are fixed");
            let power: Vec<f32> = spectrum.iter().map(Complex::norm_sqr).collect();
            for (band, (first, weights)) in self.bands.iter().enumerate() {
                let energy: f32 = power[*first..].iter().zip(weights).map(|(x, w)| x * w).sum();
                self.frames.push((energy.max(1e-10).ln() - self.norm[band]) / self.norm[MELS + band]);
            }
            at += HOP;
        }
        self.waiting.drain(..at);
        let ready = self.frames.len() / (FRAMES * MELS) * FRAMES * MELS;
        self.frames.drain(..ready).collect::<Vec<_>>().chunks(FRAMES * MELS).map(<[f32]>::to_vec).collect()
    }

    /// Fills up the last block with silence.
    pub fn finish(&mut self) -> Vec<Vec<f32>> {
        let missing = FRAMES * HOP - self.frames.len() / MELS * HOP;
        self.hear(&vec![0.0; missing])
    }
}

/// Bands from 20 to 7600 Hz, closer together where hearing is finer.
fn bands() -> Vec<(usize, Vec<f32>)> {
    let mel = |hertz: f32| 2595.0 * (1.0 + hertz / 700.0).log10();
    let (low, high) = (mel(20.0), mel(7600.0));
    let edge = |i: usize| {
        let place = low + (high - low) * i as f32 / (MELS + 1) as f32;
        700.0 * (10f32.powf(place / 2595.0) - 1.0)
    };
    let band = |i: usize| {
        let (left, middle, right) = (edge(i), edge(i + 1), edge(i + 2));
        let weights: Vec<f32> = (0..=WINDOW / 2)
            .map(|bin| {
                let hertz = bin as f32 * RATE / WINDOW as f32;
                let slope = ((hertz - left) / (middle - left)).min((right - hertz) / (right - middle));
                slope.max(0.0) * 2.0 / (right - left)
            })
            .collect();
        let first = weights.iter().position(|x| *x > 0.0).unwrap_or(0);
        let last = weights.iter().rposition(|x| *x > 0.0).unwrap_or(0);
        (first, weights[first..=last].to_vec())
    };
    (0..MELS).map(band).collect()
}

const BEAM: usize = 16;
const TOP: usize = 12;
const PRUNE: f32 = -12.0;
/// How much the word list counts, and what each new word gains, as set by the maker of the speech model.
const WORDS: f32 = 0.14;
const NEW_WORD: f32 = 1.4;

#[derive(Clone)]
struct Path {
    done: String,
    word: String,
    context: Context,
    /// Log chances of the path when the last step was silent, and when it was not.
    silent: f32,
    voiced: f32,
    words: f32,
    last: usize,
}

impl Path {
    fn heard(&self) -> f32 {
        add(self.silent, self.voiced)
    }

    fn text(&self) -> String {
        format!("{} {}", self.done, self.word).trim().to_owned()
    }
}

/// Letter scores to words. It keeps the best few readings, and lets the word list choose between them.
pub struct Reader {
    pieces: Vec<String>,
    paths: Vec<Path>,
}

impl Reader {
    /// The first piece is silence, and a piece that begins with `▁` begins a word.
    pub fn new(pieces: Vec<String>, words: &Words) -> Self {
        let context = Context(Some(words.start), Some(words.start));
        let path = Path {
            done: String::new(),
            word: String::new(),
            context,
            silent: 0.0,
            voiced: f32::NEG_INFINITY,
            words: 0.0,
            last: 0,
        };
        Self { pieces, paths: vec![path] }
    }

    /// Takes a row of log scores for each step.
    pub fn read(&mut self, words: &Words, scores: &[f32]) {
        for step in scores.chunks_exact(self.pieces.len()) {
            self.step(words, step);
        }
    }

    fn step(&mut self, words: &Words, scores: &[f32]) {
        let mut top: Vec<usize> = (0..scores.len()).filter(|i| scores[*i] > PRUNE).collect();
        top.sort_unstable_by(|a, b| scores[*b].total_cmp(&scores[*a]));
        top.truncate(TOP);

        let mut next: Vec<Path> = Vec::new();
        let mut places: HashMap<(String, usize), usize> = HashMap::new();
        let mut place = |next: &mut Vec<Path>, path: Path| {
            *places.entry((format!("{} {}", path.done, path.word), path.last)).or_insert_with(|| {
                next.push(Path { silent: f32::NEG_INFINITY, voiced: f32::NEG_INFINITY, ..path });
                next.len() - 1
            })
        };
        for path in &self.paths {
            for piece in &top {
                let score = scores[*piece];
                if *piece == 0 {
                    let at = place(&mut next, path.clone());
                    next[at].silent = add(next[at].silent, path.heard() + score);
                    continue;
                }
                let same = *piece == path.last;
                if same {
                    let at = place(&mut next, path.clone());
                    next[at].voiced = add(next[at].voiced, path.voiced + score);
                }
                // The same piece twice needs a silence between.
                let before = if same { path.silent } else { path.heard() };
                if before > f32::NEG_INFINITY {
                    let longer = extend(path, &self.pieces[*piece], *piece, words);
                    let at = place(&mut next, longer);
                    next[at].voiced = add(next[at].voiced, before + score);
                }
            }
        }
        next.sort_by(|a, b| (b.heard() + b.words).total_cmp(&(a.heard() + a.words)));
        next.truncate(BEAM);
        self.paths = next;
    }

    /// The best reading so far.
    pub fn text(&self) -> String {
        self.paths.first().map_or_default(Path::text)
    }

    /// The best reading once the speaker has stopped.
    pub fn finish(&self, words: &Words) -> String {
        let total = |path: &Path| {
            let ended = end_word(path, words);
            path.heard() + ended.words + WORDS * words.chance(ended.context, Some(words.stop))
        };
        self.paths.iter().max_by(|a, b| total(a).total_cmp(&total(b))).map_or_default(Path::text)
    }
}

fn extend(path: &Path, piece: &str, id: usize, words: &Words) -> Path {
    let mut longer = path.clone();
    if let Some(start) = piece.strip_prefix('▁') {
        longer = end_word(path, words);
        start.clone_into(&mut longer.word);
    } else {
        longer.word.push_str(piece);
    }
    longer.last = id;
    longer
}

fn end_word(path: &Path, words: &Words) -> Path {
    let mut path = path.clone();
    if !path.word.is_empty() {
        let id = words.id(&path.word);
        path.words += WORDS * words.chance(path.context, id) + NEW_WORD;
        path.context = path.context.then(id);
        path.done = path.text();
        path.word.clear();
    }
    path
}

fn add(a: f32, b: f32) -> f32 {
    let (small, large) = if a < b { (a, b) } else { (b, a) };
    if small == f32::NEG_INFINITY { large } else { large + (small - large).exp().ln_1p() }
}
