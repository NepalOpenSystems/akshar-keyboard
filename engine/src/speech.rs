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
        let weights = triangle(edge(i), edge(i + 1), edge(i + 2), WINDOW);
        let first = weights.iter().position(|x| *x > 0.0).unwrap_or(0);
        let last = weights.iter().rposition(|x| *x > 0.0).unwrap_or(0);
        (first, weights[first..=last].to_vec())
    };
    (0..MELS).map(band).collect()
}

/// A stretch of a recording that the larger model reads in one go, at most and at least.
const LONGEST: usize = 20 * RATE as usize;
const SHORTEST: usize = 10 * RATE as usize;
const FFT: usize = 512;

/// A whole recording to what the larger model hears: a grid for each stretch, one band after the other.
pub fn prepare(samples: &[f32]) -> Vec<Vec<f32>> {
    stretches(trim(samples)).into_iter().map(grid).filter(|grid| !grid.is_empty()).collect()
}

/// Leaves out the silence around the words, because the model makes up letters in it.
fn trim(samples: &[f32]) -> &[f32] {
    const PIECE: usize = RATE as usize / 10;
    let energy: Vec<f32> =
        samples.chunks(PIECE).map(|x| x.iter().map(|x| x * x).sum::<f32>() / x.len() as f32).collect();
    // A fiftieth as loud as the loudest moment.
    let floor = energy.iter().copied().fold(0.0, f32::max) / 2500.0;
    let Some(first) = energy.iter().position(|x| *x > floor) else { return &[] };
    let last = energy.iter().rposition(|x| *x > floor).unwrap_or(first);
    &samples[first.saturating_sub(3) * PIECE..samples.len().min((last + 4) * PIECE)]
}

/// Cuts a long recording where it is quietest.
fn stretches(mut samples: &[f32]) -> Vec<&[f32]> {
    let mut found = Vec::new();
    while samples.len() > LONGEST {
        let energy = |at: &usize| samples[*at..*at + RATE as usize / 5].iter().map(|x| x * x).sum::<f32>();
        let quietest = (SHORTEST..LONGEST - RATE as usize / 5)
            .step_by(HOP)
            .min_by(|a, b| energy(a).total_cmp(&energy(b)))
            .expect("the range is not empty");
        let (stretch, rest) = samples.split_at(quietest + RATE as usize / 10);
        found.push(stretch);
        samples = rest;
    }
    found.push(samples);
    found
}

/// The same steps as `NeMo`, which trained the model. Each band is compared with itself over the whole stretch.
fn grid(samples: &[f32]) -> Vec<f32> {
    let steps = samples.len() / HOP;
    if steps < 2 {
        return Vec::new();
    }
    let fft = RealFftPlanner::new().plan_fft_forward(FFT);
    let mut spectrum = fft.make_output_vec();
    let mut sound = vec![0.0; FFT / 2];
    sound.push(samples[0]);
    sound.extend(samples.windows(2).map(|pair| pair[1] - 0.97 * pair[0]));
    sound.resize(sound.len() + FFT / 2, 0.0);
    let hann: Vec<f32> =
        (0..WINDOW).map(|i| 0.5 - 0.5 * (2.0 * PI * i as f32 / (WINDOW - 1) as f32).cos()).collect();
    let edge = (FFT - WINDOW) / 2;
    let bands = even_bands();
    let mut grid = vec![0.0; MELS * steps];
    for step in 0..steps {
        let mut frame = vec![0.0; FFT];
        for (i, weight) in hann.iter().enumerate() {
            frame[edge + i] = sound[step * HOP + edge + i] * weight;
        }
        fft.process(&mut frame, &mut spectrum).expect("the sizes are fixed");
        for (band, weights) in bands.iter().enumerate() {
            let energy: f32 = spectrum.iter().zip(weights).map(|(x, w)| x.norm_sqr() * w).sum();
            grid[band * steps + step] = (energy + 2f32.powi(-24)).ln();
        }
    }
    for band in grid.chunks_exact_mut(steps) {
        let mean = band.iter().sum::<f32>() / steps as f32;
        let spread = band.iter().map(|x| (x - mean).powi(2)).sum::<f32>() / (steps - 1) as f32;
        for x in band {
            *x = (*x - mean) / (spread.sqrt() + 1e-5);
        }
    }
    grid
}

/// Bands from 0 to 8000 Hz: evenly spaced up to 1000 Hz, then wider and wider.
fn even_bands() -> Vec<Vec<f32>> {
    let step = 6.4f32.ln() / 27.0;
    let top = 15.0 + 8f32.ln() / step;
    let edge = |i: usize| {
        let place = top * i as f32 / (MELS + 1) as f32;
        if place < 15.0 { place * 200.0 / 3.0 } else { 1000.0 * ((place - 15.0) * step).exp() }
    };
    (0..MELS).map(|i| triangle(edge(i), edge(i + 1), edge(i + 2), FFT)).collect()
}

fn triangle(left: f32, middle: f32, right: f32, window: usize) -> Vec<f32> {
    (0..=window / 2)
        .map(|bin| {
            let hertz = bin as f32 * RATE / window as f32;
            let slope = ((hertz - left) / (middle - left)).min((right - hertz) / (right - middle));
            slope.max(0.0) * 2.0 / (right - left)
        })
        .collect()
}

const BEAM: usize = 16;
const TOP: usize = 12;
const PRUNE: f32 = -12.0;

/// How far to trust the word list with a model's scores.
#[derive(Clone, Copy)]
pub struct Trust {
    /// How much the word list counts.
    pub words: f32,
    /// What each new word gains.
    pub new_word: f32,
}

/// As set by the maker of the small model.
pub const LIVE: Trust = Trust { words: 0.14, new_word: 1.4 };
/// The best of thirty on the FLEURS `dev` recordings, which are not in any of our results.
pub const WHOLE: Trust = Trust { words: 0.2, new_word: 1.0 };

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
    silence: usize,
    trust: Trust,
}

impl Reader {
    /// `silence` is the place of the piece that stands for it. A piece that begins with `▁` begins a word.
    pub fn new(pieces: Vec<String>, silence: usize, trust: Trust, words: &Words) -> Self {
        let context = Context(Some(words.start), Some(words.start));
        let path = Path {
            done: String::new(),
            word: String::new(),
            context,
            silent: 0.0,
            voiced: f32::NEG_INFINITY,
            words: 0.0,
            last: silence,
        };
        Self { pieces, paths: vec![path], silence, trust }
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
                if *piece == self.silence {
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
                    let longer = extend(path, &self.pieces[*piece], *piece, words, self.trust);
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
            let ended = end_word(path, words, self.trust);
            path.heard() + ended.words + self.trust.words * words.chance(ended.context, Some(words.stop))
        };
        self.paths.iter().max_by(|a, b| total(a).total_cmp(&total(b))).map_or_default(Path::text)
    }
}

/// Takes out signs that cannot stand where the larger model sometimes puts them, such as a second vowel sign.
pub fn tidy(text: &str) -> String {
    let vowel = |c: char| matches!(c, '\u{93e}'..='\u{94c}');
    let mark = |c: char| matches!(c, '\u{901}'..='\u{903}');
    let mut tidied = String::with_capacity(text.len());
    let mut last = ' ';
    for c in text.chars() {
        let joins = c == '\u{94d}';
        let after_sign = vowel(last) || mark(last) || last == '\u{94d}';
        let misplaced =
            ((vowel(c) || joins) && (after_sign || last == ' ')) || (mark(c) && (mark(last) || last == ' '));
        if !misplaced {
            tidied.push(c);
            last = c;
        }
    }
    tidied
}

fn extend(path: &Path, piece: &str, id: usize, words: &Words, trust: Trust) -> Path {
    let mut longer = path.clone();
    if let Some(start) = piece.strip_prefix('▁') {
        longer = end_word(path, words, trust);
        start.clone_into(&mut longer.word);
    } else {
        longer.word.push_str(piece);
    }
    longer.last = id;
    longer
}

fn end_word(path: &Path, words: &Words, trust: Trust) -> Path {
    let mut path = path.clone();
    if !path.word.is_empty() {
        let id = words.id(&path.word);
        path.words += trust.words * words.chance(path.context, id) + trust.new_word;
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

#[cfg(test)]
mod tests {
    use super::*;

    fn hum(seconds: f32) -> Vec<f32> {
        (0..(seconds * RATE) as usize).map(|i| 0.3 * (2.0 * PI * 1000.0 * i as f32 / RATE).sin()).collect()
    }

    #[test]
    fn a_hum_is_loudest_in_its_own_band() {
        let mut sound = vec![0.0; RATE as usize];
        sound.extend(hum(1.0));
        let grid = grid(&sound);
        let steps = grid.len() / MELS;
        assert_eq!(steps, 200);
        assert!(grid.iter().all(|x| x.is_finite()));
        // Band 28 is around 1000 Hz, and the hum begins half way.
        let band = &grid[28 * steps..29 * steps];
        assert!(band[150] > 0.5 && band[50] < -0.5);
    }

    #[test]
    fn a_long_recording_is_cut_where_it_is_quiet() {
        let mut sound = hum(14.0);
        sound.extend(vec![0.0; RATE as usize]);
        sound.extend(hum(14.0));
        let cut = stretches(&sound);
        assert_eq!(cut.len(), 2);
        assert_eq!(cut[0].len() + cut[1].len(), sound.len());
        assert!((14 * RATE as usize..15 * RATE as usize).contains(&cut[0].len()));
    }

    #[test]
    fn misplaced_signs_go_and_good_words_stay() {
        assert_eq!(tidy("पेसाापछि महत्त्वाकां्क्षी"), "पेसापछि महत्त्वाकांक्षी");
        for good in ["पाउँदै हुँ", "दुःख", "श्रीमान् र म", "काठमाडौंमा", "ज्ञान कृपया", "गर्\u{200d}यो"]
        {
            assert_eq!(tidy(good), good);
        }
    }

    #[test]
    fn silence_around_the_words_is_left_out() {
        let mut sound = vec![0.0001; 2 * RATE as usize];
        sound.extend(hum(1.0));
        sound.extend(vec![0.0001; 2 * RATE as usize]);
        let kept = trim(&sound).len() as f32 / RATE;
        assert!((1.5..1.7).contains(&kept), "{kept}");
        assert_eq!(trim(&hum(1.0)).len(), RATE as usize);
    }

    #[test]
    fn hardly_any_sound_gives_nothing() {
        assert_eq!(prepare(&[]).len(), 0);
        assert_eq!(prepare(&[0.1; 200]).len(), 0);
        assert_eq!(prepare(&vec![0.0; 20 * RATE as usize]).len(), 0);
    }
}
