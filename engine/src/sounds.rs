//! How words sound, so that loose English spelling can find Nepali words: `cha`, `chha` and `xa` all reach छ.
//!
//! A word becomes a row of sounds, and each sound remembers which "a" follows it: none, a short one or a long one.
//! People leave that vowel out or in as they please, so words are found without it and then ranked by how well it
//! fits.

/// The "a" after a sound.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum A {
    None,
    Short,
    Long,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Sound {
    pub letter: u8,
    /// Tells apart spellings that share a letter, such as `s` and `sh`.
    pub form: u8,
    pub double: bool,
    pub a: A,
}

/// Holds the "a" of a word that begins with one.
const START: u8 = b'^';

#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Sounds(pub Vec<Sound>);

impl Sounds {
    fn push(&mut self, letter: u8, form: u8) {
        if let Some(last) = self.0.last_mut()
            && last.letter == letter
            && last.a == A::None
            && !matches!(letter, b'i' | b'u' | b'e' | b'o')
        {
            // पक्का is also "paka".
            last.form = last.form.max(form);
            last.double = true;
            return;
        }
        self.0.push(Sound { letter, form, double: false, a: A::None });
    }

    fn a(&mut self, a: A) {
        if self.0.last().is_none_or(|last| last.a != A::None) {
            self.0.push(Sound { letter: START, form: 0, double: false, a: A::None });
        }
        if let Some(last) = self.0.last_mut() {
            last.a = a;
        }
    }

    pub fn key(&self) -> Vec<u8> {
        self.0.iter().map(|sound| sound.letter).collect()
    }
}

/// English letters, two or three at a time first.
const TYPED: [(&str, u8, u8); 37] = [
    ("chh", b'c', 2),
    ("kh", b'K', 0),
    ("gh", b'G', 0),
    ("ch", b'c', 1),
    ("jh", b'J', 0),
    ("th", b'T', 0),
    ("dh", b'D', 0),
    ("ph", b'f', 0),
    ("bh", b'B', 0),
    ("sh", b's', 1),
    ("ee", b'i', 2),
    ("ii", b'i', 2),
    ("oo", b'u', 2),
    ("uu", b'u', 2),
    ("k", b'k', 0),
    ("q", b'k', 0),
    ("g", b'g', 0),
    ("c", b'k', 0),
    ("x", b'c', 2),
    ("j", b'j', 0),
    ("z", b'j', 0),
    ("t", b't', 0),
    ("d", b'd', 0),
    ("n", b'n', 0),
    ("p", b'p', 0),
    ("f", b'f', 0),
    ("b", b'b', 0),
    ("v", b'b', 1),
    ("w", b'b', 1),
    ("m", b'm', 0),
    ("y", b'y', 0),
    ("r", b'r', 0),
    ("l", b'l', 0),
    ("s", b's', 0),
    ("h", b'h', 0),
    ("i", b'i', 0),
    ("u", b'u', 0),
];

/// Common spellings that do not follow the sound of the word.
const HABITS: [(&str, &str); 2] = [("kathmandu", "kathmadau"), ("irako", "iraheko")];

/// Reads English letters. Anything else gives `None`.
pub fn typed(text: &str) -> Option<Sounds> {
    let mut text = text.to_ascii_lowercase();
    for (habit, sound) in HABITS {
        text = text.replace(habit, sound);
    }
    let mut sounds = Sounds::default();
    let mut rest = text.as_str();
    while !rest.is_empty() {
        let used = if rest.starts_with('a') {
            let count = rest.len() - rest.trim_start_matches('a').len();
            sounds.a(if count > 1 { A::Long } else { A::Short });
            count
        } else if rest.starts_with("ou") {
            sounds.a(A::Short);
            sounds.push(b'u', 0);
            2
        } else if let Some(vowel) = rest.bytes().next().filter(|c| matches!(c, b'e' | b'o'))
            && !rest.starts_with("ee")
            && !rest.starts_with("oo")
        {
            sounds.push(vowel, 0);
            1
        } else {
            let (letters, letter, form) = TYPED.iter().find(|x| rest.starts_with(x.0))?;
            sounds.push(*letter, *form);
            letters.len()
        };
        rest = &rest[used..];
    }
    Some(sounds)
}

/// Reads a Nepali word. `clear` leaves out the light sounds of ँ, ः and a last ं, which few people type.
pub fn nepali(word: &str, clear: bool) -> Sounds {
    const VIRAMA: char = '\u{94d}';
    let mut sounds = Sounds::default();
    let mut letters = word.chars().filter(|c| !matches!(c, '\u{93c}' | '\u{200c}' | '\u{200d}')).peekable();
    while let Some(c) = letters.next() {
        let next = letters.peek().copied();
        let (letter, form) = match c {
            'क' => (b'k', 0),
            'ख' => (b'K', 0),
            'ग' => (b'g', 0),
            'घ' => (b'G', 0),
            'च' => (b'c', 1),
            'छ' => (b'c', 2),
            'ज' => (b'j', 0),
            'झ' => (b'J', 0),
            'ट' | 'त' => (b't', 0),
            'ठ' | 'थ' => (b'T', 0),
            'ड' | 'द' => (b'd', 0),
            'ढ' | 'ध' => (b'D', 0),
            'ङ' | 'ञ' | 'ण' | 'न' => (b'n', 0),
            'प' => (b'p', 0),
            'फ' => (b'f', 0),
            'ब' => (b'b', 0),
            'भ' => (b'B', 0),
            'म' => (b'm', 0),
            'य' => (b'y', 0),
            'र' => (b'r', 0),
            'ल' | 'ळ' => (b'l', 0),
            'व' => (b'b', 1),
            'श' | 'ष' => (b's', 1),
            'स' => (b's', 0),
            'ह' => (b'h', 0),
            _ => {
                vowel(&mut sounds, c, next, clear);
                continue;
            }
        };
        if c == 'ज' && next == Some(VIRAMA) {
            letters.next();
            if letters.peek() == Some(&'ञ') {
                // ज्ञान is "gyan".
                letters.next();
                sounds.push(b'g', 0);
                sounds.push(b'y', 0);
            } else {
                sounds.push(letter, form);
                continue;
            }
        } else {
            sounds.push(letter, form);
        }
        if c == 'ङ' && next != Some(VIRAMA) {
            sounds.push(b'g', 0);
        }
        match letters.peek() {
            Some(&VIRAMA) => {
                letters.next();
            }
            Some('\u{93e}'..='\u{94c}') => {}
            _ => sounds.a(A::Short),
        }
    }
    sounds
}

fn vowel(sounds: &mut Sounds, c: char, next: Option<char>, clear: bool) {
    match c {
        'अ' => sounds.a(A::Short),
        'आ' | 'ा' => sounds.a(A::Long),
        'इ' | 'ि' => sounds.push(b'i', 0),
        'ई' | 'ी' => sounds.push(b'i', 1),
        'उ' | 'ु' => sounds.push(b'u', 0),
        'ऊ' | 'ू' => sounds.push(b'u', 1),
        'ए' | 'े' => sounds.push(b'e', 0),
        'ओ' | 'ो' => sounds.push(b'o', 0),
        'ऐ' | 'ै' => {
            sounds.a(A::Short);
            sounds.push(b'i', 0);
        }
        'औ' | 'ौ' => {
            sounds.a(A::Short);
            sounds.push(b'u', 0);
        }
        'ऋ' | 'ृ' => {
            sounds.push(b'r', 0);
            sounds.push(b'i', 0);
        }
        'ॐ' => {
            sounds.push(b'o', 0);
            sounds.push(b'm', 0);
        }
        'ं' if matches!(next, Some('प' | 'फ' | 'ब' | 'भ' | 'म' | 'व')) => sounds.push(b'm', 0),
        'ं' if next.is_some() || !clear => sounds.push(b'n', 0),
        'ँ' if !clear => sounds.push(b'n', 0),
        'ः' if !clear => sounds.push(b'h', 0),
        _ => {}
    }
}

/// How far typed sounds are from the start of a word that has the same letters. 0 is a perfect fit.
pub fn distance(typed: &Sounds, word: &Sounds) -> f32 {
    let whole = typed.0.len() == word.0.len();
    let end = typed.0.len().saturating_sub(1);
    let mut total = 0.0;
    for (i, (typed, now)) in typed.0.iter().zip(&word.0).enumerate() {
        let next = word.0.get(i + 1);
        // A vowel right after makes "ai" or "au", which nobody mistakes for "i" or "u".
        let joined = next.is_some_and(|next| matches!(next.letter, b'i' | b'u'));
        let last = next.is_none();
        let still_typing = i == end && !whole && typed.a == A::None;
        total += match (typed.a, now.a) {
            _ if still_typing => 0.0,
            (A::None, A::Short) if last => 0.0,
            (A::None, A::Short) | (A::Short | A::Long, A::None) if joined => 4.0,
            (A::None, A::Short) => 0.8,
            (A::Short, A::Short) if last => 0.3,
            (A::Short, A::Long) => 0.2,
            (A::None, A::Long) => 4.0,
            (A::Long, A::Short) => 2.5,
            (A::Short | A::Long, A::None) => 2.0,
            _ => 0.0,
        };
        total += match (typed.letter, typed.form, now.form) {
            (b'c', 1, 2) | (b's', 0, 1) => 0.4,
            (b'c', 2, 1) => 2.0,
            (b's', 1, 0) => 1.0,
            (b'b', 1, 0) => 1.5,
            (b'b', 0, 1) => 0.3,
            (b'i' | b'u', 2, 0) => 0.7,
            _ => 0.0,
        };
        if typed.double != now.double {
            total += 1.0;
        }
    }
    total
}

#[cfg(test)]
mod tests {
    use super::*;

    fn fits(typed_text: &str, word: &str) -> Option<f32> {
        let typed = typed(typed_text)?;
        [false, true]
            .map(|clear| nepali(word, clear))
            .iter()
            .filter(|word| word.key() == typed.key())
            .map(|word| distance(&typed, word))
            .reduce(f32::min)
    }

    #[test]
    fn everyday_spellings_reach_their_words() {
        for (typed, word) in [
            ("ma", "म"),
            ("cha", "छ"),
            ("chha", "छ"),
            ("xa", "छ"),
            ("ghar", "घर"),
            ("nepal", "नेपाल"),
            ("namaste", "नमस्ते"),
            ("mero", "मेरो"),
            ("aama", "आमा"),
            ("bhai", "भाइ"),
            ("gyan", "ज्ञान"),
            ("sambidhan", "संविधान"),
            ("tapai", "तपाईं"),
            ("tapain", "तपाईं"),
            ("paka", "पक्का"),
            ("pakka", "पक्का"),
            ("aunu", "आउनु"),
            ("kahan", "कहाँ"),
            ("kaha", "कहाँ"),
            ("krishna", "कृष्ण"),
            ("sadak", "सडक"),
            ("chau", "छौ"),
            ("thulo", "ठूलो"),
            ("kathmandu", "काठमाडौं"),
            ("garirako", "गरिरहेको"),
        ] {
            assert!(fits(typed, word).is_some_and(|x| x < 2.0), "{typed} {word} {:?}", fits(typed, word));
        }
    }

    #[test]
    fn the_better_fit_is_nearer() {
        assert!(fits("kaam", "काम") < fits("kaam", "कम"));
        assert!(fits("kam", "कम") < fits("kam", "काम"));
        assert!(fits("shah", "शाह") < fits("shah", "साह"));
        assert!(fits("bhat", "भात") < fits("bhat", "भट्ट"));
        assert!(fits("sathi", "साथी") < fits("sathi", "साथै"));
        assert_eq!(fits("ghar", "गर"), None);
    }

    #[test]
    fn only_english_letters_are_read() {
        assert!(typed("नेपाल").is_none());
        assert!(typed("ma2").is_none());
    }
}
