//! XDG Desktop Entry parser and application launcher service.
//!
//! Indexes installed applications across standard XDG directories and NixOS
//! system profiles, providing fast search/fuzzy ranking and sub-process execution.

use std::collections::{HashMap, HashSet};
use std::fs;
use std::path::{Path, PathBuf};
use std::sync::{Arc, OnceLock, RwLock};
use tracing::{debug, info};

/// Metadata representation of a desktop action inside a desktop application.
#[derive(Debug, Clone, serde::Serialize, serde::Deserialize, PartialEq, Eq, Default)]
pub struct DesktopAction {
    pub id: String,
    pub name: String,
    pub exec: String,
    pub icon: String,
}

/// Metadata representation of an indexed desktop application.
#[derive(Debug, Clone, serde::Serialize, serde::Deserialize, PartialEq, Eq, Default)]
pub struct AppEntry {
    pub id: String,
    pub name: String,
    pub comment: String,
    pub exec: String,
    pub icon: String,
    pub categories: Vec<String>,
    pub keywords: Vec<String>,
    #[serde(default)]
    pub actions: Vec<DesktopAction>,
    #[serde(skip)]
    pub name_lower: String,
    #[serde(skip)]
    pub comment_lower: String,
    #[serde(skip)]
    pub exec_lower: String,
    #[serde(skip)]
    pub categories_lower: Vec<String>,
    #[serde(skip)]
    pub keywords_lower: Vec<String>,
    #[serde(skip)]
    pub acronym: Vec<char>,
}

impl AppEntry {
    /// Precomputes lowercase strings and acronym for high-performance matching and sorting.
    pub fn precompute(&mut self) {
        self.name_lower = self.name.to_lowercase();
        self.comment_lower = self.comment.to_lowercase();
        self.exec_lower = self.exec.to_lowercase();
        self.categories_lower = self.categories.iter().map(|c| c.to_lowercase()).collect();
        self.keywords_lower = self.keywords.iter().map(|k| k.to_lowercase()).collect();
        self.acronym = LauncherService::extract_acronym(&self.name);
    }

    /// Builder helper to precompute lowercase strings and acronym.
    pub fn with_precomputed(mut self) -> Self {
        self.precompute();
        self
    }
}

/// In-memory cache for fast launcher queries.
static APPS_CACHE: OnceLock<Arc<RwLock<Vec<AppEntry>>>> = OnceLock::new();

/// Service provider for desktop applications.
pub struct LauncherService;

impl LauncherService {
    /// Return all cached applications, initializing the cache on first access.
    pub fn get_apps() -> Vec<AppEntry> {
        let cache = APPS_CACHE.get_or_init(|| {
            let apps = Self::scan_all_desktop_entries();
            info!("LauncherService indexed {} desktop applications", apps.len());
            Arc::new(RwLock::new(apps))
        });
        cache.read().unwrap_or_else(std::sync::PoisonError::into_inner).clone()
    }

    /// Refresh the cached applications index.
    pub fn reload() {
        let apps = Self::scan_all_desktop_entries();
        if let Some(cache) = APPS_CACHE.get() {
            let mut w = cache.write().unwrap_or_else(std::sync::PoisonError::into_inner);
            *w = apps;
        } else {
            let _ = APPS_CACHE.set(Arc::new(RwLock::new(apps)));
        }
    }

    /// Search indexed applications matching query, returning up to `limit` entries.
    pub fn search(query: &str, limit: usize) -> Vec<AppEntry> {
        let cache = APPS_CACHE.get_or_init(|| {
            let apps = Self::scan_all_desktop_entries();
            info!("LauncherService indexed {} desktop applications", apps.len());
            Arc::new(RwLock::new(apps))
        });
        let apps_guard = cache.read().unwrap_or_else(std::sync::PoisonError::into_inner);
        let q = query.trim().to_lowercase();

        if limit == 0 {
            return Vec::new();
        }

        if q.is_empty() {
            return apps_guard.iter().take(limit).cloned().collect();
        }

        let mut scored: Vec<(i32, &AppEntry)> = apps_guard
            .iter()
            .filter_map(|app| {
                let score = Self::calculate_score(app, &q);
                if score > 0 {
                    Some((score, app))
                } else {
                    None
                }
            })
            .collect();

        // Sort descending by score, then ascending by name
        let cmp = |(s1, a1): &(i32, &AppEntry), (s2, a2): &(i32, &AppEntry)| {
            s2.cmp(s1).then_with(|| {
                let n1: std::borrow::Cow<str> = if a1.name_lower.is_empty() && !a1.name.is_empty() {
                    std::borrow::Cow::Owned(a1.name.to_lowercase())
                } else {
                    std::borrow::Cow::Borrowed(&a1.name_lower)
                };
                let n2: std::borrow::Cow<str> = if a2.name_lower.is_empty() && !a2.name.is_empty() {
                    std::borrow::Cow::Owned(a2.name.to_lowercase())
                } else {
                    std::borrow::Cow::Borrowed(&a2.name_lower)
                };
                n1.cmp(&n2)
            })
        };

        if scored.len() > limit {
            scored.select_nth_unstable_by(limit, cmp);
            scored[..limit].sort_by(cmp);
            scored.into_iter().take(limit).map(|(_, app)| app.clone()).collect()
        } else {
            scored.sort_by(cmp);
            scored.into_iter().map(|(_, app)| app.clone()).collect()
        }
    }

    /// Launch application command asynchronously in a detached process (zero intermediate shell forks).
    pub fn launch(exec_cmd: &str) -> std::io::Result<()> {
        let clean_cmd = Self::clean_exec(exec_cmd);
        debug!("Launching application command: {}", clean_cmd);

        let mut parts = clean_cmd.split_whitespace();
        if let Some(bin) = parts.next() {
            let args: Vec<&str> = parts.collect();
            let mut cmd = std::process::Command::new(bin);
            cmd.args(&args)
                .stdin(std::process::Stdio::null())
                .stdout(std::process::Stdio::null())
                .stderr(std::process::Stdio::null());
            match cmd.spawn() {
                Ok(mut child) => {
                    std::thread::Builder::new()
                        .name("launcher-reaper".into())
                        .spawn(move || {
                            let _ = child.wait();
                        })
                        .ok();
                    Ok(())
                }
                Err(_) => {
                    // Fallback to shell only if direct binary lookup fails
                    std::process::Command::new("sh")
                        .args(["-c", &format!("{} &", clean_cmd)])
                        .stdin(std::process::Stdio::null())
                        .stdout(std::process::Stdio::null())
                        .stderr(std::process::Stdio::null())
                        .spawn()
                        .map(|mut child| {
                            std::thread::Builder::new()
                                .name("launcher-reaper".into())
                                .spawn(move || {
                                    let _ = child.wait();
                                })
                                .ok();
                        })
                }
            }
        } else {
            Ok(())
        }
    }

    fn calculate_score(app: &AppEntry, q: &str) -> i32 {
        let name_lower: std::borrow::Cow<str> = if app.name_lower.is_empty() && !app.name.is_empty() {
            std::borrow::Cow::Owned(app.name.to_lowercase())
        } else {
            std::borrow::Cow::Borrowed(&app.name_lower)
        };
        let comment_lower: std::borrow::Cow<str> = if app.comment_lower.is_empty() && !app.comment.is_empty() {
            std::borrow::Cow::Owned(app.comment.to_lowercase())
        } else {
            std::borrow::Cow::Borrowed(&app.comment_lower)
        };
        let exec_lower: std::borrow::Cow<str> = if app.exec_lower.is_empty() && !app.exec.is_empty() {
            std::borrow::Cow::Owned(app.exec.to_lowercase())
        } else {
            std::borrow::Cow::Borrowed(&app.exec_lower)
        };

        if *name_lower == *q {
            return 1000;
        }

        if name_lower.starts_with(q) {
            return 500 + (100 - name_lower.len().min(100) as i32);
        }

        if name_lower.contains(q) {
            return 300;
        }

        let q_chars: Vec<char> = q.chars().collect();
        if q_chars.len() >= 2 {
            let fallback_acronym;
            let acronym: &[char] = if !app.acronym.is_empty() {
                &app.acronym
            } else {
                fallback_acronym = Self::extract_acronym(&app.name);
                &fallback_acronym
            };
            if acronym == q_chars.as_slice() {
                return 280;
            } else if acronym.starts_with(&q_chars) {
                return 260;
            }
        }

        if !app.keywords_lower.is_empty() {
            for kw_lower in &app.keywords_lower {
                if kw_lower == q {
                    return 250;
                }
                if kw_lower.starts_with(q) {
                    return 200;
                }
                if kw_lower.contains(q) {
                    return 150;
                }
            }
        } else {
            for kw in &app.keywords {
                let kw_lower = kw.to_lowercase();
                if kw_lower == *q {
                    return 250;
                }
                if kw_lower.starts_with(q) {
                    return 200;
                }
                if kw_lower.contains(q) {
                    return 150;
                }
            }
        }

        if comment_lower.contains(q) {
            return 100;
        }

        if exec_lower.contains(q) {
            return 80;
        }

        // Typo tolerance via restricted Damerau-Levenshtein distance
        if q_chars.len() >= 4 {
            if let Some(score) = Self::typo_match_score(&app.name, &name_lower, &q_chars) {
                return score;
            }
        }

        // Advanced fuzzy subsequence match in app name
        let fuzzy = Self::fuzzy_match_score(&name_lower, q);
        if fuzzy > 0 {
            return fuzzy;
        }

        0
    }

    fn is_word_boundary(prev: char, curr: char) -> bool {
        !prev.is_alphanumeric()
            || (prev.is_alphabetic()
                && prev.is_lowercase()
                && curr.is_alphabetic()
                && curr.is_uppercase())
    }

    pub(crate) fn extract_acronym(name: &str) -> Vec<char> {
        let chars: Vec<char> = name.chars().collect();
        let mut initials = Vec::new();
        let mut prev_char: Option<char> = None;

        for &c in &chars {
            if c.is_alphanumeric() {
                let is_start = prev_char.is_none_or(|prev| Self::is_word_boundary(prev, c));
                if is_start {
                    for lc in c.to_lowercase() {
                        initials.push(lc);
                    }
                }
            }
            prev_char = Some(c);
        }
        initials
    }

    fn split_words(name: &str) -> Vec<String> {
        let chars: Vec<char> = name.chars().collect();
        let mut words = Vec::new();
        let mut current_word = Vec::new();
        let mut prev_char: Option<char> = None;

        for &c in &chars {
            if c.is_alphanumeric() {
                let is_boundary = prev_char.is_some_and(|prev| Self::is_word_boundary(prev, c));
                if is_boundary && !current_word.is_empty() {
                    words.push(current_word.into_iter().collect::<String>().to_lowercase());
                    current_word = Vec::new();
                }
                current_word.push(c);
            } else if !current_word.is_empty() {
                words.push(current_word.into_iter().collect::<String>().to_lowercase());
                current_word = Vec::new();
            }
            prev_char = Some(c);
        }
        if !current_word.is_empty() {
            words.push(current_word.into_iter().collect::<String>().to_lowercase());
        }
        words
    }

    fn damerau_levenshtein_restricted(s: &[char], t: &[char]) -> usize {
        let m = s.len();
        let n = t.len();
        if m == 0 {
            return n;
        }
        if n == 0 {
            return m;
        }

        let mut d = vec![vec![0usize; n + 1]; m + 1];

        for (i, row) in d.iter_mut().enumerate().take(m + 1) {
            row[0] = i;
        }
        for (j, val) in d[0].iter_mut().enumerate().take(n + 1) {
            *val = j;
        }

        for i in 1..=m {
            for j in 1..=n {
                let cost = if s[i - 1] == t[j - 1] { 0 } else { 1 };
                let mut min_val = (d[i - 1][j] + 1)
                    .min(d[i][j - 1] + 1)
                    .min(d[i - 1][j - 1] + cost);

                if i > 1 && j > 1 && s[i - 1] == t[j - 2] && s[i - 2] == t[j - 1] {
                    min_val = min_val.min(d[i - 2][j - 2] + 1);
                }

                d[i][j] = min_val;
            }
        }

        d[m][n]
    }

    fn typo_match_score(name: &str, name_lower: &str, q_chars: &[char]) -> Option<i32> {
        let q_len = q_chars.len();
        if q_len < 4 {
            return None;
        }

        let max_allowed_dist = if q_len >= 7 { 2 } else { 1 };
        let mut min_dist = usize::MAX;

        let words = Self::split_words(name);
        let mut candidates: Vec<Vec<char>> = words
            .into_iter()
            .map(|w| w.chars().collect())
            .collect();

        let name_chars: Vec<char> = name_lower.chars().collect();
        if !candidates.iter().any(|c| c == &name_chars) {
            candidates.push(name_chars);
        }

        for cand in &candidates {
            // Compare against full candidate word
            let dist = Self::damerau_levenshtein_restricted(q_chars, cand);
            if dist > 0 && dist <= max_allowed_dist {
                min_dist = min_dist.min(dist);
            }

            // Compare against prefix of candidate word of same length as query
            if cand.len() >= q_len {
                let prefix = &cand[..q_len];
                let dist_prefix = Self::damerau_levenshtein_restricted(q_chars, prefix);
                if dist_prefix > 0 && dist_prefix <= max_allowed_dist {
                    min_dist = min_dist.min(dist_prefix);
                }
            }
        }

        if min_dist <= max_allowed_dist {
            let score = 70 - 15 * (min_dist as i32);
            Some(score.max(1))
        } else {
            None
        }
    }

    fn fuzzy_match_score(text: &str, pattern: &str) -> i32 {
        if pattern.is_empty() {
            return 0;
        }
        let text_lower: Vec<char> = text.chars().collect();
        let pat_lower: Vec<char> = pattern.chars().collect();

        let mut score = 0;
        let mut t_idx = 0;
        let mut p_idx = 0;
        let mut prev_matched_idx: Option<usize> = None;

        while t_idx < text_lower.len() && p_idx < pat_lower.len() {
            if text_lower[t_idx] == pat_lower[p_idx] {
                score += 10;
                // Word boundary bonus
                if t_idx == 0 || !text_lower[t_idx - 1].is_alphanumeric() {
                    score += 30;
                }
                // Consecutive match bonus
                if let Some(prev) = prev_matched_idx {
                    if t_idx == prev + 1 {
                        score += 20;
                    } else {
                        let gap = (t_idx - prev) as i32;
                        score -= gap.min(10);
                    }
                }
                prev_matched_idx = Some(t_idx);
                p_idx += 1;
            }
            t_idx += 1;
        }

        if p_idx == pat_lower.len() {
            score.max(1) + 60
        } else if pat_lower.len() >= 4 && p_idx == pat_lower.len() - 1 {
            score.max(1)
        } else {
            0
        }
    }

    /// Strip XDG field codes (%f, %u, %F, %U, etc.) from desktop Exec string.
    pub fn clean_exec(raw_exec: &str) -> String {
        let mut tokens = Vec::new();
        for part in raw_exec.split_whitespace() {
            if part.starts_with('%') {
                continue;
            }
            tokens.push(part);
        }
        tokens.join(" ")
    }

    /// Discover application directories respecting XDG specs and NixOS profiles.
    fn search_directories() -> Vec<PathBuf> {
        let mut dirs = Vec::new();

        // 1. User applications (~/.local/share/applications)
        if let Ok(home) = std::env::var("HOME") {
            dirs.push(PathBuf::from(home).join(".local/share/applications"));
        }

        // 2. XDG_DATA_HOME
        if let Ok(data_home) = std::env::var("XDG_DATA_HOME") {
            dirs.push(PathBuf::from(data_home).join("applications"));
        }

        // 3. NixOS Home Manager user profile
        if let (Ok(home), Ok(user)) = (std::env::var("HOME"), std::env::var("USER")) {
            dirs.push(PathBuf::from(format!("/etc/profiles/per-user/{}/share/applications", user)));
            dirs.push(PathBuf::from(home).join(".nix-profile/share/applications"));
        }

        // 4. NixOS system profile
        dirs.push(PathBuf::from("/run/current-system/sw/share/applications"));

        // 5. Standard XDG_DATA_DIRS
        if let Ok(data_dirs) = std::env::var("XDG_DATA_DIRS") {
            for dir in data_dirs.split(':') {
                dirs.push(PathBuf::from(dir).join("applications"));
            }
        }

        // 6. Generic Linux fallbacks
        dirs.push(PathBuf::from("/usr/local/share/applications"));
        dirs.push(PathBuf::from("/usr/share/applications"));

        dirs
    }

    /// Read all .desktop files and construct deduplicated list of applications.
    fn scan_all_desktop_entries() -> Vec<AppEntry> {
        let mut seen_ids = HashSet::new();
        let mut entries = Vec::new();

        for dir in Self::search_directories() {
            if !dir.is_dir() {
                continue;
            }

            let rd = match fs::read_dir(&dir) {
                Ok(r) => r,
                Err(_) => continue,
            };

            for item in rd.flatten() {
                let path = item.path();
                if path.extension().and_then(|s| s.to_str()) != Some("desktop") {
                    continue;
                }

                let file_name = path.file_stem().and_then(|s| s.to_str()).unwrap_or("");
                if file_name.is_empty() || seen_ids.contains(file_name) {
                    continue;
                }

                if let Some(app) = Self::parse_desktop_file(&path, file_name) {
                    seen_ids.insert(file_name.to_string());
                    entries.push(app);
                }
            }
        }

        entries.sort_by(|a, b| {
            let n1: std::borrow::Cow<str> = if a.name_lower.is_empty() && !a.name.is_empty() {
                std::borrow::Cow::Owned(a.name.to_lowercase())
            } else {
                std::borrow::Cow::Borrowed(&a.name_lower)
            };
            let n2: std::borrow::Cow<str> = if b.name_lower.is_empty() && !b.name.is_empty() {
                std::borrow::Cow::Owned(b.name.to_lowercase())
            } else {
                std::borrow::Cow::Borrowed(&b.name_lower)
            };
            n1.cmp(&n2)
        });
        entries
    }

    /// Parse a single .desktop file.
    pub fn parse_desktop_file(path: &Path, id: &str) -> Option<AppEntry> {
        let content = fs::read_to_string(path).ok()?;
        Self::parse_desktop_content(&content, id)
    }

    /// Parse content string from a desktop file.
    pub fn parse_desktop_content(content: &str, id: &str) -> Option<AppEntry> {
        #[derive(Default)]
        struct RawAction {
            name: String,
            exec: String,
            icon: String,
        }

        enum Section {
            None,
            DesktopEntry,
            DesktopAction(String),
            Other,
        }

        let mut current_section = Section::None;
        let mut name = String::new();
        let mut comment = String::new();
        let mut exec = String::new();
        let mut icon = String::new();
        let mut categories = Vec::new();
        let mut keywords = Vec::new();
        let mut actions_list: Vec<String> = Vec::new();
        let mut no_display = false;
        let mut is_application = false;
        let mut raw_actions: HashMap<String, RawAction> = HashMap::new();

        for line in content.lines() {
            let trimmed = line.trim();
            if trimmed.is_empty() || trimmed.starts_with('#') {
                continue;
            }

            if trimmed.starts_with('[') {
                let header = trimmed
                    .strip_prefix('[')
                    .and_then(|s| s.strip_suffix(']'))
                    .map(str::trim)
                    .unwrap_or("");
                if header == "Desktop Entry" {
                    current_section = Section::DesktopEntry;
                } else if let Some(action_id) = header.strip_prefix("Desktop Action ") {
                    let aid = action_id.trim();
                    if !aid.is_empty() {
                        current_section = Section::DesktopAction(aid.to_string());
                    } else {
                        current_section = Section::Other;
                    }
                } else {
                    current_section = Section::Other;
                }
                continue;
            }

            match &current_section {
                Section::DesktopEntry => {
                    if let Some((key, val)) = trimmed.split_once('=') {
                        let key = key.trim();
                        let val = val.trim();

                        match key {
                            "Type" => {
                                if val == "Application" {
                                    is_application = true;
                                }
                            }
                            "Name" if name.is_empty() => {
                                name = val.to_string();
                            }
                            "Comment" if comment.is_empty() => {
                                comment = val.to_string();
                            }
                            "Exec" if exec.is_empty() => {
                                exec = val.to_string();
                            }
                            "Icon" if icon.is_empty() => {
                                icon = val.to_string();
                            }
                            "NoDisplay" | "Hidden" => {
                                if val.eq_ignore_ascii_case("true") {
                                    no_display = true;
                                }
                            }
                            "Categories" => {
                                categories = val
                                    .split(';')
                                    .map(|s| s.trim().to_string())
                                    .filter(|s| !s.is_empty())
                                    .collect();
                            }
                            "Keywords" => {
                                keywords = val
                                    .split(';')
                                    .map(|s| s.trim().to_string())
                                    .filter(|s| !s.is_empty())
                                    .collect();
                            }
                            "Actions" => {
                                actions_list = val
                                    .split(';')
                                    .map(|s| s.trim().to_string())
                                    .filter(|s| !s.is_empty())
                                    .collect();
                            }
                            _ => {}
                        }
                    }
                }
                Section::DesktopAction(action_id) => {
                    if let Some((key, val)) = trimmed.split_once('=') {
                        let key = key.trim();
                        let val = val.trim();

                        let action_entry = raw_actions.entry(action_id.clone()).or_default();
                        match key {
                            "Name" if action_entry.name.is_empty() => {
                                action_entry.name = val.to_string();
                            }
                            "Exec" if action_entry.exec.is_empty() => {
                                action_entry.exec = val.to_string();
                            }
                            "Icon" if action_entry.icon.is_empty() => {
                                action_entry.icon = val.to_string();
                            }
                            _ => {}
                        }
                    }
                }
                _ => {}
            }
        }

        if !is_application || no_display || name.is_empty() || exec.is_empty() {
            return None;
        }

        let clean_exec_str = Self::clean_exec(&exec);

        let mut actions = Vec::new();
        let mut seen_actions = HashSet::new();
        for act_id in actions_list {
            if !seen_actions.insert(act_id.clone()) {
                continue;
            }
            if let Some(raw) = raw_actions.get(&act_id) {
                if raw.name.is_empty() || raw.exec.is_empty() {
                    continue;
                }
                let clean_action_exec = Self::clean_exec(&raw.exec);
                if clean_action_exec.is_empty() {
                    continue;
                }
                let action_icon = if raw.icon.is_empty() {
                    icon.clone()
                } else {
                    raw.icon.clone()
                };
                actions.push(DesktopAction {
                    id: act_id,
                    name: raw.name.clone(),
                    exec: clean_action_exec,
                    icon: action_icon,
                });
            }
        }

        let name_lower = name.to_lowercase();
        let comment_lower = comment.to_lowercase();
        let exec_lower = clean_exec_str.to_lowercase();
        let categories_lower = categories.iter().map(|c| c.to_lowercase()).collect();
        let keywords_lower = keywords.iter().map(|k| k.to_lowercase()).collect();
        let acronym = Self::extract_acronym(&name);

        Some(AppEntry {
            id: id.to_string(),
            name,
            comment,
            exec: clean_exec_str,
            icon,
            categories,
            keywords,
            actions,
            name_lower,
            comment_lower,
            exec_lower,
            categories_lower,
            keywords_lower,
            acronym,
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_desktop_actions_follow_actions_key_order() {
        let content = "[Desktop Action stray]\nName=Fora do Actions\nExec=x --stray\n\n[Desktop Entry]\nType=Application\nName=Firefox\nExec=firefox %u\nIcon=firefox\nActions=new-private-window;new-window;broken;\n\n[Desktop Action new-window]\nName=Nova janela\nExec=firefox --new-window %u\n\n[Desktop Action new-private-window]\nName=Nova janela anônima\nExec=firefox --private-window %U\nIcon=firefox-private\n\n[Desktop Action broken]\nName=Sem exec\n";
        let app = LauncherService::parse_desktop_content(content, "firefox.desktop").expect("entrada principal");
        assert_eq!(app.name, "Firefox", "grupo de ação antes da entrada não quebra o parse");
        let got: Vec<(&str, &str, &str)> = app.actions.iter().map(|a| (a.name.as_str(), a.exec.as_str(), a.icon.as_str())).collect();
        assert_eq!(
            got,
            vec![("Nova janela anônima", "firefox --private-window", "firefox-private"), ("Nova janela", "firefox --new-window", "firefox")],
            "ordem de Actions=, sem field codes, ícone herdado; sem Exec e fora da lista são descartadas"
        );
        let plain = LauncherService::parse_desktop_content("[Desktop Entry]\nType=Application\nName=Foot\nExec=foot\n", "foot.desktop").unwrap();
        assert!(plain.actions.is_empty());
    }

    #[test]
    fn test_parse_desktop_content() {
        let sample = r#"
[Desktop Entry]
Name=Firefox Web Browser
Comment=Browse the World Wide Web
Exec=firefox %u
Icon=firefox
Terminal=false
Type=Application
Categories=Network;WebBrowser;
Keywords=web;browser;internet;
"#;

        let entry = LauncherService::parse_desktop_content(sample, "firefox")
            .expect("Expected entry to parse");
        assert_eq!(entry.name, "Firefox Web Browser");
        assert_eq!(entry.exec, "firefox");
        assert_eq!(entry.icon, "firefox");
        assert_eq!(entry.categories, vec!["Network", "WebBrowser"]);
        assert!(entry.keywords.contains(&"internet".to_string()));
    }

    #[test]
    fn test_nodisplay_ignored() {
        let sample = r#"
[Desktop Entry]
Name=Hidden App
Exec=hidden
Type=Application
NoDisplay=true
"#;
        assert!(LauncherService::parse_desktop_content(sample, "hidden").is_none());
    }

    #[test]
    fn test_search_and_ranking() {
        let app1 = AppEntry {
            id: "code".into(),
            name: "Visual Studio Code".into(),
            comment: "Code Editing. Redefined.".into(),
            exec: "code".into(),
            icon: "code".into(),
            categories: vec!["Development".into()],
            keywords: vec!["editor".into(), "ide".into()],
            actions: Vec::new(),
            ..Default::default()
        };

        let app2 = AppEntry {
            id: "firefox".into(),
            name: "Firefox".into(),
            comment: "Web Browser".into(),
            exec: "firefox".into(),
            icon: "firefox".into(),
            categories: vec!["Network".into()],
            keywords: vec!["web".into()],
            actions: Vec::new(),
            ..Default::default()
        };

        let score_code = LauncherService::calculate_score(&app1, "code");
        let score_firefox = LauncherService::calculate_score(&app2, "code");

        assert!(score_code > score_firefox);
        assert_eq!(score_firefox, 0);

        let score_editor = LauncherService::calculate_score(&app1, "editor");
        assert!(score_editor > 0);
    }

    #[test]
    fn test_acronym_ranking() {
        let chrome = AppEntry {
            id: "chrome".into(),
            name: "Google Chrome".into(),
            comment: "Access the Internet".into(),
            exec: "google-chrome-stable".into(),
            icon: "google-chrome".into(),
            categories: vec!["Network".into()],
            keywords: vec![],
            actions: Vec::new(),
            ..Default::default()
        };

        let magic_cards = AppEntry {
            id: "magic-cards".into(),
            name: "Magic Cards".into(),
            comment: "Card game".into(),
            exec: "magic-cards".into(),
            icon: "magic-cards".into(),
            categories: vec!["Game".into()],
            keywords: vec![],
            actions: Vec::new(),
            ..Default::default()
        };

        let vsc = AppEntry {
            id: "code".into(),
            name: "Visual Studio Code".into(),
            comment: "Code editor".into(),
            exec: "code".into(),
            icon: "code".into(),
            categories: vec!["Development".into()],
            keywords: vec![],
            actions: Vec::new(),
            ..Default::default()
        };

        let libreoffice = AppEntry {
            id: "libreoffice".into(),
            name: "LibreOffice".into(),
            comment: "Office suite".into(),
            exec: "soffice".into(),
            icon: "libreoffice".into(),
            categories: vec!["Office".into()],
            keywords: vec![],
            actions: Vec::new(),
            ..Default::default()
        };

        // "gc" -> Google Chrome > 0 and > Magic Cards
        let score_gc_chrome = LauncherService::calculate_score(&chrome, "gc");
        let score_gc_magic = LauncherService::calculate_score(&magic_cards, "gc");
        assert!(score_gc_chrome > 0);
        assert!(
            score_gc_chrome > score_gc_magic,
            "Google Chrome ('gc': {}) should rank higher than Magic Cards ({})",
            score_gc_chrome,
            score_gc_magic
        );
        assert_eq!(score_gc_chrome, 280);

        // "vsc" -> Visual Studio Code > 0 (exact acronym = 280)
        let score_vsc = LauncherService::calculate_score(&vsc, "vsc");
        assert!(score_vsc > 0);
        assert_eq!(score_vsc, 280);

        // "vs" -> prefix of acronym for Visual Studio Code = 260
        let score_vs = LauncherService::calculate_score(&vsc, "vs");
        assert_eq!(score_vs, 260);

        // "lo" -> LibreOffice acronym transition (minúscula->maiúscula) = 280
        let score_lo = LauncherService::calculate_score(&libreoffice, "lo");
        assert_eq!(score_lo, 280);
    }

    #[test]
    fn test_typo_tolerance_ranking() {
        let firefox = AppEntry {
            id: "firefox".into(),
            name: "Firefox".into(),
            comment: "Web Browser".into(),
            exec: "firefox".into(),
            icon: "firefox".into(),
            categories: vec!["Network".into()],
            keywords: vec!["web".into()],
            actions: Vec::new(),
            ..Default::default()
        };

        let abd_app = AppEntry {
            id: "abd".into(),
            name: "abdefg".into(),
            comment: "Some application".into(),
            exec: "abdefg".into(),
            icon: "abd".into(),
            categories: vec![],
            keywords: vec![],
            actions: Vec::new(),
            ..Default::default()
        };

        // "firfox", "fierfox" (transposition), "frefox" find Firefox
        let score_firfox = LauncherService::calculate_score(&firefox, "firfox");
        let score_fierfox = LauncherService::calculate_score(&firefox, "fierfox");
        let score_frefox = LauncherService::calculate_score(&firefox, "frefox");

        assert!(score_firfox > 0, "'firfox' must find Firefox");
        assert!(score_fierfox > 0, "'fierfox' (transposition) must find Firefox");
        assert!(score_frefox > 0, "'frefox' must find Firefox");

        // Typos are scored below exec (80), e.g. 70 - 15 * dist (55 for dist 1)
        assert_eq!(score_firfox, 55);
        assert_eq!(score_fierfox, 55);
        assert_eq!(score_frefox, 55);

        // "abc" (3 chars) vs "abd..." -> 0 (typo tolerance disabled for len < 4)
        let score_abc = LauncherService::calculate_score(&abd_app, "abc");
        assert_eq!(score_abc, 0, "3-char query 'abc' must not match 'abdefg' via typo");

        // "xyzw" does not match Firefox (score 0)
        let score_xyzw = LauncherService::calculate_score(&firefox, "xyzw");
        assert_eq!(score_xyzw, 0, "'xyzw' must have score 0 for Firefox");

        // Distance 2 accepted for length >= 7
        // "firefooxx" (len 9) vs "firefox" -> dist 2
        let score_dist2 = LauncherService::calculate_score(&firefox, "firefoxx");
        assert!(score_dist2 > 0, "len >= 7 should accept distance 2");
    }

    #[test]
    fn test_desktop_actions_firefox_sample() {
        let sample = r#"
[Desktop Entry]
Name=Firefox Web Browser
Comment=Browse the World Wide Web
Exec=firefox %u
Icon=firefox
Type=Application
Actions=new-window;new-private-window;

[Desktop Action new-window]
Name=Open a New Window
Exec=firefox --new-window %u

[Desktop Action new-private-window]
Name=Open a New Private Window
Exec=firefox --private-window %u
Icon=firefox-private

[Desktop Action unlisted-action]
Name=Unlisted Action
Exec=firefox --unlisted
"#;

        let entry = LauncherService::parse_desktop_content(sample, "firefox")
            .expect("Expected entry to parse");
        assert_eq!(entry.actions.len(), 2);
        assert_eq!(entry.actions[0].id, "new-window");
        assert_eq!(entry.actions[0].name, "Open a New Window");
        assert_eq!(entry.actions[0].exec, "firefox --new-window");
        assert_eq!(entry.actions[0].icon, "firefox");

        assert_eq!(entry.actions[1].id, "new-private-window");
        assert_eq!(entry.actions[1].name, "Open a New Private Window");
        assert_eq!(entry.actions[1].exec, "firefox --private-window");
        assert_eq!(entry.actions[1].icon, "firefox-private");
    }

    #[test]
    fn test_desktop_action_missing_exec_discarded() {
        let sample = r#"
[Desktop Entry]
Name=Test App
Exec=testapp
Type=Application
Actions=act-valid;act-no-exec;act-no-name;

[Desktop Action act-valid]
Name=Valid Action
Exec=testapp --valid

[Desktop Action act-no-exec]
Name=No Exec Action

[Desktop Action act-no-name]
Exec=testapp --no-name
"#;

        let entry = LauncherService::parse_desktop_content(sample, "testapp")
            .expect("Expected entry to parse");
        assert_eq!(entry.actions.len(), 1);
        assert_eq!(entry.actions[0].id, "act-valid");
        assert_eq!(entry.actions[0].name, "Valid Action");
        assert_eq!(entry.actions[0].exec, "testapp --valid");
    }

    #[test]
    fn test_desktop_entry_without_actions() {
        let sample = r#"
[Desktop Entry]
Name=Simple App
Exec=simpleapp
Type=Application

[Desktop Action orphaned]
Name=Orphaned Action
Exec=simpleapp --orphan
"#;

        let entry = LauncherService::parse_desktop_content(sample, "simpleapp")
            .expect("Expected entry to parse");
        assert!(entry.actions.is_empty());
    }

    #[test]
    fn test_desktop_action_before_desktop_entry() {
        let sample = r#"
[Desktop Action pre-action]
Name=Pre Action
Exec=app --pre %U

[Desktop Entry]
Name=App With Pre Group
Exec=app %f
Icon=app-icon
Type=Application
Actions=pre-action;
"#;

        let entry = LauncherService::parse_desktop_content(sample, "preapp")
            .expect("Expected entry to parse");
        assert_eq!(entry.name, "App With Pre Group");
        assert_eq!(entry.exec, "app");
        assert_eq!(entry.actions.len(), 1);
        assert_eq!(entry.actions[0].id, "pre-action");
        assert_eq!(entry.actions[0].name, "Pre Action");
        assert_eq!(entry.actions[0].exec, "app --pre");
        assert_eq!(entry.actions[0].icon, "app-icon");
    }

    #[test]
    fn test_precomputed_equivalence_and_partial_sort() {
        let app = AppEntry {
            id: "vsc".into(),
            name: "Visual Studio Code".into(),
            comment: "Code editor".into(),
            exec: "code".into(),
            icon: "code".into(),
            categories: vec!["Development".into()],
            keywords: vec!["editor".into(), "ide".into()],
            actions: Vec::new(),
            ..Default::default()
        };

        let app_pre = app.clone().with_precomputed();
        assert_eq!(app_pre.name_lower, "visual studio code");
        assert_eq!(app_pre.comment_lower, "code editor");
        assert_eq!(app_pre.exec_lower, "code");
        assert_eq!(app_pre.categories_lower, vec!["development"]);
        assert_eq!(app_pre.keywords_lower, vec!["editor", "ide"]);
        assert_eq!(app_pre.acronym, vec!['v', 's', 'c']);

        // Scores must match identically
        for q in &["code", "visual", "vsc", "vs", "editor", "ide", "edtor"] {
            let s_raw = LauncherService::calculate_score(&app, q);
            let s_pre = LauncherService::calculate_score(&app_pre, q);
            assert_eq!(s_raw, s_pre, "Score mismatch for query '{}'", q);
        }
    }
}
