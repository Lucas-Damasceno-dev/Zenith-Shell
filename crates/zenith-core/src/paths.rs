//! Resolução única dos diretórios de configuração Luau/JSON do Zenith.
//!
//! Ordem de precedência (a primeira existente vence em buscas de arquivo):
//! 1. `$ZENITH_CONFIG_DIR` (definido pelo daemon a partir do script principal, systemd ou testes)
//! 2. `$XDG_CONFIG_HOME/zenith`
//! 3. `~/.config/zenith`
//! 4. `config/zenith` e `../../config/zenith` (execução a partir do repositório / crates)
//! 5. `/run/current-system/sw/share/zenith` (instalação de sistema NixOS)

use std::path::{Path, PathBuf};

/// Diretórios candidatos existentes, sem duplicatas (compara caminhos canonicalizados).
pub fn config_dirs() -> Vec<PathBuf> {
    let mut candidates = Vec::new();
    if let Ok(dir) = std::env::var("ZENITH_CONFIG_DIR") {
        if !dir.trim().is_empty() {
            candidates.push(PathBuf::from(dir));
        }
    }
    if let Ok(xdg) = std::env::var("XDG_CONFIG_HOME") {
        if !xdg.trim().is_empty() {
            candidates.push(PathBuf::from(xdg).join("zenith"));
        }
    }
    if let Ok(home) = std::env::var("HOME") {
        candidates.push(PathBuf::from(home).join(".config/zenith"));
    }
    candidates.push(PathBuf::from("config/zenith"));
    candidates.push(PathBuf::from("../../config/zenith"));
    candidates.push(PathBuf::from("/run/current-system/sw/share/zenith"));

    let mut seen = Vec::new();
    candidates
        .into_iter()
        .filter(|p| p.is_dir())
        .filter(|p| {
            let canon = p.canonicalize().unwrap_or_else(|_| p.clone());
            if seen.contains(&canon) {
                false
            } else {
                seen.push(canon);
                true
            }
        })
        .collect()
}

/// Primeiro arquivo existente em `config_dirs()` para o caminho relativo dado.
pub fn find_config_file(relative: impl AsRef<Path>) -> Option<PathBuf> {
    let relative = relative.as_ref();
    config_dirs().into_iter().map(|d| d.join(relative)).find(|p| p.is_file())
}

fn find_overlay_script_exact(name: &str) -> Option<PathBuf> {
    config_dirs().into_iter().find_map(|dir| {
        std::fs::read_dir(dir.join("overlays")).ok()?.flatten().map(|e| e.path()).find(|p| {
            let ext_ok = matches!(p.extension().and_then(|e| e.to_str()), Some("luau") | Some("lua"));
            let stem_ok = p.file_stem().and_then(|s| s.to_str()).is_some_and(|s| s.eq_ignore_ascii_case(name));
            ext_ok && stem_ok && p.is_file()
        })
    })
}

/// Resolve friendly/legacy overlay aliases (e.g. `AudioPopup` -> `Audio`, `PowerMenu` -> `Power`)
/// when no direct `overlays/<name>.luau` exists.
pub fn overlay_alias_fallback(name: &str) -> Option<String> {
    let lower = name.to_ascii_lowercase();
    let mapped = match lower.as_str() {
        "lock" => Some("LockScreen"),
        "frame" => Some("ScreenFrame"),
        "audiopopup" => Some("Audio"),
        "networkpopup" => Some("Network"),
        "bluetoothpopup" => Some("Bluetooth"),
        "batterypopup" => Some("Battery"),
        "calendarpopup" => Some("Calendar"),
        "wallpaperpopup" => Some("Wallpaper"),
        "clipboardpopup" => Some("Clipboard"),
        "systemmonitorpopup" => Some("SystemMonitor"),
        "powermenu" => Some("Power"),
        _ => None,
    };
    if let Some(m) = mapped {
        return Some(m.to_string());
    }
    if lower.ends_with("popup") && name.len() > 5 {
        return Some(name[..name.len() - 5].to_string());
    }
    if lower.ends_with("menu") && name.len() > 4 {
        return Some(name[..name.len() - 4].to_string());
    }
    None
}

/// Script de overlay `overlays/<Name>.luau` (`.lua` legado), sem diferenciar maiúsculas:
/// `zenith toggle settings` e `zenith toggle Settings` abrem `overlays/Settings.luau`.
/// Aceita fallback amigável para aliases `*Popup` / `*Menu` apenas se o nome direto não existir.
pub fn find_overlay_script(name: &str) -> Option<PathBuf> {
    find_overlay_script_exact(name).or_else(|| {
        let fallback = overlay_alias_fallback(name)?;
        find_overlay_script_exact(&fallback)
    })
}

/// Retorna o nome canônico do overlay (stem do arquivo resolvido em `overlays/`, ou `name` se não encontrado).
pub fn resolve_overlay_canonical_id(name: &str) -> String {
    if let Some(path) = find_overlay_script(name) {
        if let Some(stem) = path.file_stem().and_then(|s| s.to_str()) {
            return stem.to_string();
        }
    }
    overlay_alias_fallback(name).unwrap_or_else(|| name.to_string())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_config_dirs_are_unique_and_existing() {
        let dirs = config_dirs();
        for d in &dirs {
            assert!(d.is_dir(), "{} não existe", d.display());
        }
        let canon: Vec<_> = dirs.iter().map(|d| d.canonicalize().unwrap()).collect();
        let mut dedup = canon.clone();
        dedup.dedup();
        assert_eq!(canon.len(), dedup.len());
    }

    #[test]
    fn test_find_overlay_script_resolves_repo_launcher() {
        // Executado a partir de crates/zenith-core: ../../config/zenith é o fallback do repositório.
        assert!(find_overlay_script("Launcher").is_some());
        assert_eq!(find_overlay_script("launcher"), find_overlay_script("Launcher"));
        assert_eq!(find_overlay_script("AudioPopup"), find_overlay_script("Audio"));
        assert_eq!(find_overlay_script("PowerMenu"), find_overlay_script("Power"));
        assert_eq!(resolve_overlay_canonical_id("DockMenu"), "DockMenu");
        assert_eq!(resolve_overlay_canonical_id("SystemMonitorPopup"), "SystemMonitor");
        assert!(find_overlay_script("DefinitelyMissingOverlay").is_none());
    }
}
