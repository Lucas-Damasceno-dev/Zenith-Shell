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

/// Script de overlay `overlays/<Name>.luau` (`.lua` legado), sem diferenciar maiúsculas:
/// `zenith toggle settings` e `zenith toggle Settings` abrem `overlays/Settings.luau`.
pub fn find_overlay_script(name: &str) -> Option<PathBuf> {
    config_dirs().into_iter().find_map(|dir| {
        std::fs::read_dir(dir.join("overlays")).ok()?.flatten().map(|e| e.path()).find(|p| {
            let ext_ok = matches!(p.extension().and_then(|e| e.to_str()), Some("luau") | Some("lua"));
            let stem_ok = p.file_stem().and_then(|s| s.to_str()).is_some_and(|s| s.eq_ignore_ascii_case(name));
            ext_ok && stem_ok && p.is_file()
        })
    })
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
        assert!(find_overlay_script("DefinitelyMissingOverlay").is_none());
    }
}
