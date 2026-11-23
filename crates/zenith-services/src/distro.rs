//! Detecção de distribuição Linux (`/etc/os-release`) e metadados NixOS.

use std::path::Path;
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct DistroInfo {
    pub id: String,
    pub name: String,
    pub version: String,
    pub is_nixos: bool,
    pub generation: String,
    pub nixos_config_path: String,
}

impl Default for DistroInfo {
    fn default() -> Self {
        Self {
            id: "linux".to_string(),
            name: "Linux".to_string(),
            version: String::new(),
            is_nixos: false,
            generation: String::new(),
            nixos_config_path: String::new(),
        }
    }
}

pub struct DistroService;

impl DistroService {
    /// Parseia o conteúdo de `/etc/os-release` em campos limpos (função pura testável).
    pub fn parse_os_release(content: &str) -> (String, String, String) {
        let mut id = String::new();
        let mut pretty = String::new();
        let mut name = String::new();
        let mut version = String::new();

        for raw_line in content.lines() {
            let line = raw_line.trim();
            if line.is_empty() || line.starts_with('#') {
                continue;
            }
            let Some((k, v)) = line.split_once('=') else {
                continue;
            };
            let val = v.trim().trim_matches('"').trim_matches('\'').to_string();
            match k.trim() {
                "ID" => id = val.to_ascii_lowercase(),
                "PRETTY_NAME" => pretty = val,
                "NAME" => name = val,
                "VERSION_ID" => version = val,
                _ => {}
            }
        }
        let final_id = if id.is_empty() { "linux".to_string() } else { id };
        let final_name = if !pretty.is_empty() {
            pretty
        } else if !name.is_empty() {
            name
        } else {
            final_id.clone()
        };
        (final_id, final_name, version)
    }

    /// Extrai o número da geração a partir do alvo de `/nix/var/nix/profiles/system` (ex.: `system-142-link` -> `142`).
    pub fn parse_nixos_generation_link(target: &str) -> String {
        let base = Path::new(target)
            .file_name()
            .and_then(|s| s.to_str())
            .unwrap_or(target);
        if let Some(rest) = base.strip_prefix("system-") {
            if let Some(num) = rest.strip_suffix("-link") {
                if !num.is_empty() && num.chars().all(|c| c.is_ascii_digit()) {
                    return num.to_string();
                }
            }
        }
        String::new()
    }

    /// Detecta a distribuição atual e metadados NixOS (quando aplicável).
    pub fn detect() -> DistroInfo {
        let content = std::fs::read_to_string("/etc/os-release").unwrap_or_default();
        let (id, name, version) = Self::parse_os_release(&content);
        let is_nixos = id == "nixos" || Path::new("/etc/NIXOS").exists();

        let mut generation = String::new();
        let mut nixos_config_path = String::new();

        if is_nixos {
            if let Ok(target) = std::fs::read_link("/nix/var/nix/profiles/system") {
                generation = Self::parse_nixos_generation_link(&target.to_string_lossy());
            }
            for candidate in ["/etc/nixos/flake.nix", "/etc/nixos/configuration.nix"] {
                if Path::new(candidate).exists() {
                    nixos_config_path = "/etc/nixos".to_string();
                    break;
                }
            }
        }

        DistroInfo {
            id,
            name,
            version,
            is_nixos,
            generation,
            nixos_config_path,
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_parse_os_release_nixos_and_arch() {
        let nix_sample = r#"
NAME=NixOS
ID=nixos
VERSION_ID="25.05"
PRETTY_NAME="NixOS 25.05 (Warbler)"
"#;
        let (id, name, ver) = DistroService::parse_os_release(nix_sample);
        assert_eq!(id, "nixos");
        assert_eq!(name, "NixOS 25.05 (Warbler)");
        assert_eq!(ver, "25.05");

        let arch_sample = "ID=arch\nNAME=\"Arch Linux\"\n";
        let (id2, name2, ver2) = DistroService::parse_os_release(arch_sample);
        assert_eq!(id2, "arch");
        assert_eq!(name2, "Arch Linux");
        assert_eq!(ver2, "");
    }

    #[test]
    fn test_parse_nixos_generation_link() {
        assert_eq!(DistroService::parse_nixos_generation_link("system-142-link"), "142");
        assert_eq!(DistroService::parse_nixos_generation_link("/nix/var/nix/profiles/system-89-link"), "89");
        assert_eq!(DistroService::parse_nixos_generation_link("invalid-link"), "");
    }
}
