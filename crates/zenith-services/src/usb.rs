//! Zenith Services - Native in-process USB storage telemetry via sysfs and procfs.

use std::collections::HashMap;
use std::fs;
use std::path::{Path, PathBuf};

/// Telemetry metrics for a connected USB block storage device or partition.
#[derive(Debug, Clone, PartialEq, Eq, Default, serde::Serialize, serde::Deserialize)]
pub struct UsbDevice {
    pub name: String,
    pub device: String,
    pub size: String,
    pub mounted: bool,
    pub mount_point: Option<String>,
}

pub struct UsbService;

impl UsbService {
    /// List all connected USB devices using standard `/sys/block` and `/proc/mounts`.
    pub fn list_devices() -> Vec<UsbDevice> {
        list_usb_devices()
    }

    /// Mount a block device partition via UDisks2 D-Bus (`org.freedesktop.UDisks2.Filesystem.Mount`).
    pub fn mount(dev: &str) -> Result<String, String> {
        let obj_path = dev_path_to_udisks_object_path(dev)?;
        let conn = zbus::blocking::Connection::system()
            .map_err(|e| format!("Failed to connect to system D-Bus: {e}"))?;
        let proxy = zbus::blocking::Proxy::new(
            &conn,
            "org.freedesktop.UDisks2",
            obj_path.as_str(),
            "org.freedesktop.UDisks2.Filesystem",
        )
        .map_err(|e| format!("Failed to create UDisks2 Filesystem proxy for {dev}: {e}"))?;
        let options: HashMap<&str, zbus::zvariant::Value<'_>> = HashMap::new();
        let reply = proxy
            .call_method("Mount", &(options,))
            .map_err(|e| format!("UDisks2 Mount failed for {dev}: {e}"))?;
        reply
            .body()
            .deserialize::<String>()
            .map_err(|e| format!("Invalid UDisks2 Mount response for {dev}: {e}"))
    }

    /// Unmount a block device partition via UDisks2 D-Bus (`org.freedesktop.UDisks2.Filesystem.Unmount`).
    pub fn unmount(dev: &str) -> Result<(), String> {
        let obj_path = dev_path_to_udisks_object_path(dev)?;
        let conn = zbus::blocking::Connection::system()
            .map_err(|e| format!("Failed to connect to system D-Bus: {e}"))?;
        let proxy = zbus::blocking::Proxy::new(
            &conn,
            "org.freedesktop.UDisks2",
            obj_path.as_str(),
            "org.freedesktop.UDisks2.Filesystem",
        )
        .map_err(|e| format!("Failed to create UDisks2 Filesystem proxy for {dev}: {e}"))?;
        let options: HashMap<&str, zbus::zvariant::Value<'_>> = HashMap::new();
        proxy
            .call_method("Unmount", &(options,))
            .map_err(|e| format!("UDisks2 Unmount failed for {dev}: {e}"))?;
        Ok(())
    }

    /// Power off the underlying drive of a block device via UDisks2 D-Bus (`org.freedesktop.UDisks2.Drive.PowerOff`).
    pub fn power_off(dev: &str) -> Result<(), String> {
        let obj_path = dev_path_to_udisks_object_path(dev)?;
        let conn = zbus::blocking::Connection::system()
            .map_err(|e| format!("Failed to connect to system D-Bus: {e}"))?;
        let block_proxy = zbus::blocking::Proxy::new(
            &conn,
            "org.freedesktop.UDisks2",
            obj_path.as_str(),
            "org.freedesktop.UDisks2.Block",
        )
        .map_err(|e| format!("Failed to create UDisks2 Block proxy for {dev}: {e}"))?;
        let drive_path = block_proxy
            .get_property::<zbus::zvariant::OwnedObjectPath>("Drive")
            .map_err(|e| format!("Failed to read UDisks2 Drive property for {dev}: {e}"))?;
        if drive_path.as_str() == "/" || drive_path.as_str().is_empty() {
            return Err(format!("Device {dev} has no associated UDisks2 Drive"));
        }
        let drive_proxy = zbus::blocking::Proxy::new(
            &conn,
            "org.freedesktop.UDisks2",
            drive_path.as_str(),
            "org.freedesktop.UDisks2.Drive",
        )
        .map_err(|e| format!("Failed to create UDisks2 Drive proxy for {dev}: {e}"))?;
        let options: HashMap<&str, zbus::zvariant::Value<'_>> = HashMap::new();
        drive_proxy
            .call_method("PowerOff", &(options,))
            .map_err(|e| format!("UDisks2 PowerOff failed for {dev}: {e}"))?;
        Ok(())
    }
}

/// Converts a validated `/dev/<name>` block device path to its UDisks2 D-Bus object path.
pub fn dev_path_to_udisks_object_path(dev: &str) -> Result<String, String> {
    let name = dev
        .strip_prefix("/dev/")
        .ok_or_else(|| format!("invalid device path (expected /dev/...): {dev}"))?;
    if name.is_empty()
        || !name
            .bytes()
            .all(|b| b.is_ascii_alphanumeric() || b == b'_' || b == b'-')
    {
        return Err(format!("invalid block device name: {dev}"));
    }
    Ok(format!("/org/freedesktop/UDisks2/block_devices/{name}"))
}

/// Format sectors (512 bytes each) into a human-readable size string.
/// Base 1000, rounded integer, >= 1 GB uses GB, >= 1 MB uses MB, >= 1 KB uses KB.
pub fn format_size(sectors: u64) -> String {
    let bytes = sectors.saturating_mul(512);
    if bytes >= 1_000_000_000 {
        let gb = (bytes as f64 / 1_000_000_000.0).round() as u64;
        format!("{} GB", gb)
    } else if bytes >= 1_000_000 {
        let mb = (bytes as f64 / 1_000_000.0).round() as u64;
        format!("{} MB", mb)
    } else if bytes >= 1_000 {
        let kb = (bytes as f64 / 1_000.0).round() as u64;
        format!("{} KB", kb)
    } else {
        format!("{} B", bytes)
    }
}

/// Decodes octal escape sequences (e.g., `\040` -> ' ') from mount paths.
pub fn decode_octal_escapes(s: &str) -> String {
    let mut out = String::with_capacity(s.len());
    let mut chars = s.chars().peekable();
    while let Some(c) = chars.next() {
        if c == '\\' {
            let mut oct_digits = String::with_capacity(3);
            for _ in 0..3 {
                if let Some(&next_ch) = chars.peek() {
                    if ('0'..='7').contains(&next_ch) {
                        oct_digits.push(next_ch);
                        chars.next();
                        continue;
                    }
                }
                break;
            }
            if oct_digits.len() == 3 {
                if let Ok(val) = u8::from_str_radix(&oct_digits, 8) {
                    out.push(val as char);
                    continue;
                }
            }
            out.push('\\');
            out.push_str(&oct_digits);
        } else {
            out.push(c);
        }
    }
    out
}

fn parse_mounts(proc_mounts: &Path) -> HashMap<String, String> {
    let mut map = HashMap::new();
    let content = match fs::read_to_string(proc_mounts) {
        Ok(c) => c,
        Err(_) => return map,
    };

    for line in content.lines() {
        let line = line.trim();
        if line.is_empty() || line.starts_with('#') {
            continue;
        }
        let mut parts = line.split_whitespace();
        if let (Some(dev), Some(mount_point)) = (parts.next(), parts.next()) {
            let decoded_dev = decode_octal_escapes(dev);
            let decoded_mp = decode_octal_escapes(mount_point);
            map.insert(decoded_dev, decoded_mp);
        }
    }
    map
}

fn is_partition_name(disk_name: &str, entry_name: &str) -> bool {
    if !entry_name.starts_with(disk_name) {
        return false;
    }
    let suffix = &entry_name[disk_name.len()..];
    if suffix.is_empty() {
        return false;
    }
    if suffix.chars().all(|c| c.is_ascii_digit()) {
        return true;
    }
    if let Some(rest) = suffix.strip_prefix('p') {
        if !rest.is_empty() && rest.chars().all(|c| c.is_ascii_digit()) {
            return true;
        }
    }
    false
}

/// List all USB devices and partitions on the system (cached for 3s to avoid `/sys/block` + `/proc/mounts` I/O per frame).
pub fn list_usb_devices() -> Vec<UsbDevice> {
    use std::sync::{OnceLock, RwLock};
    use std::time::{Duration, Instant};

    static USB_CACHE: OnceLock<RwLock<(Vec<UsbDevice>, Instant)>> = OnceLock::new();
    let lock = USB_CACHE.get_or_init(|| {
        RwLock::new((Vec::new(), Instant::now() - Duration::from_secs(10)))
    });
    if let Ok(guard) = lock.read() {
        if guard.1.elapsed() < Duration::from_secs(3) {
            return guard.0.clone();
        }
    }
    let fresh = list_usb_devices_at(Path::new("/sys/block"), Path::new("/proc/mounts"));
    if let Ok(mut guard) = lock.write() {
        *guard = (fresh.clone(), Instant::now());
    }
    fresh
}

/// List all USB devices and partitions inspecting custom `sys_block` and `proc_mounts` paths.
pub fn list_usb_devices_at(sys_block: &Path, proc_mounts: &Path) -> Vec<UsbDevice> {
    let mut devices = Vec::new();
    let mounts = parse_mounts(proc_mounts);

    let entries = match fs::read_dir(sys_block) {
        Ok(e) => e,
        Err(_) => return devices,
    };

    let mut disk_entries = Vec::new();
    for entry in entries.filter_map(Result::ok) {
        let disk_name = entry.file_name().to_string_lossy().to_string();
        if disk_name.starts_with("loop")
            || disk_name.starts_with("ram")
            || disk_name.starts_with("zram")
            || disk_name.starts_with("sr")
        {
            continue;
        }
        disk_entries.push((disk_name, entry.path()));
    }
    disk_entries.sort_by(|a, b| a.0.cmp(&b.0));

    for (disk_name, disk_path) in disk_entries {
        let disk_size_str = fs::read_to_string(disk_path.join("size")).unwrap_or_default();
        let disk_sectors: u64 = disk_size_str.trim().parse().unwrap_or(0);
        if disk_sectors == 0 {
            continue;
        }

        let is_removable = fs::read_to_string(disk_path.join("removable"))
            .map(|s| s.trim() == "1")
            .unwrap_or(false);

        let dev_link = disk_path.join("device");
        let has_usb_link = dev_link
            .read_link()
            .map(|p| p.to_string_lossy().contains("/usb"))
            .unwrap_or(false)
            || fs::canonicalize(&dev_link)
                .map(|p| p.to_string_lossy().contains("/usb"))
                .unwrap_or(false);

        if !is_removable && !has_usb_link {
            continue;
        }

        // Look for partitions
        let mut partitions = Vec::new();
        if let Ok(entries) = fs::read_dir(&disk_path) {
            for part_entry in entries.filter_map(Result::ok) {
                let part_name = part_entry.file_name().to_string_lossy().to_string();
                if is_partition_name(&disk_name, &part_name) && part_entry.path().is_dir() {
                    partitions.push((part_name, part_entry.path()));
                }
            }
        }
        partitions.sort_by(|a, b| a.0.cmp(&b.0));

        let targets: Vec<(String, PathBuf)> = if partitions.is_empty() {
            vec![(disk_name.clone(), disk_path.clone())]
        } else {
            partitions
        };

        let vendor = fs::read_to_string(disk_path.join("device/vendor"))
            .or_else(|_| fs::read_to_string(disk_path.join("device").join("vendor")))
            .unwrap_or_default()
            .trim()
            .to_string();
        let model = fs::read_to_string(disk_path.join("device/model"))
            .or_else(|_| fs::read_to_string(disk_path.join("device").join("model")))
            .unwrap_or_default()
            .trim()
            .to_string();

        for (block_name, block_path) in targets {
            let dev_name = match (!vendor.is_empty(), !model.is_empty()) {
                (true, true) => format!("{} {}", vendor, model),
                (true, false) => vendor.clone(),
                (false, true) => model.clone(),
                (false, false) => block_name.clone(),
            };

            let sectors = fs::read_to_string(block_path.join("size"))
                .ok()
                .and_then(|s| s.trim().parse::<u64>().ok())
                .unwrap_or(disk_sectors);

            let size = format_size(sectors);
            let device = format!("/dev/{}", block_name);
            let mount_point = mounts.get(&device).cloned();
            let mounted = mount_point.is_some();

            devices.push(UsbDevice {
                name: dev_name,
                device,
                size,
                mounted,
                mount_point,
            });
        }
    }

    devices
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::atomic::{AtomicU64, Ordering};

    static TEST_COUNTER: AtomicU64 = AtomicU64::new(0);

    struct TempDirGuard(PathBuf);
    impl Drop for TempDirGuard {
        fn drop(&mut self) {
            let _ = fs::remove_dir_all(&self.0);
        }
    }

    fn create_test_env() -> (TempDirGuard, PathBuf, PathBuf) {
        let count = TEST_COUNTER.fetch_add(1, Ordering::SeqCst);
        let dir = std::env::temp_dir().join(format!(
            "zenith_usb_test_{}_{}_{}",
            std::process::id(),
            std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .unwrap_or_default()
                .as_nanos(),
            count
        ));
        let sys_block = dir.join("sys/block");
        let proc_dir = dir.join("proc");
        fs::create_dir_all(&sys_block).unwrap();
        fs::create_dir_all(&proc_dir).unwrap();
        let proc_mounts = proc_dir.join("mounts");
        (TempDirGuard(dir), sys_block, proc_mounts)
    }

    #[test]
    fn test_format_size() {
        // >= 1 GB
        assert_eq!(format_size(62_500_000), "32 GB"); // 32,000,000,000 B
        assert_eq!(format_size(1_953_125), "1 GB");   // 1,000,000,000 B
        // < 1 GB, >= 1 MB
        assert_eq!(format_size(1_000_000), "512 MB"); // 512,000,000 B
        assert_eq!(format_size(2_000), "1 MB");       // 1,024,000 B
        // < 1 MB, >= 1 KB
        assert_eq!(format_size(2), "1 KB");           // 1024 B
        // < 1 KB
        assert_eq!(format_size(1), "512 B");
        assert_eq!(format_size(0), "0 B");
    }

    #[test]
    fn test_decode_octal_escapes() {
        assert_eq!(decode_octal_escapes(r"/media/USB\040Drive"), "/media/USB Drive");
        assert_eq!(decode_octal_escapes(r"/mnt/my\040dir\040name"), "/mnt/my dir name");
        assert_eq!(decode_octal_escapes("/mnt/plain"), "/mnt/plain");
        assert_eq!(decode_octal_escapes(r"/mnt/backslash\134path"), "/mnt/backslash\\path");
    }

    #[test]
    fn test_usb_detection_scenarios() {
        let (_guard, sys_block, proc_mounts) = create_test_env();

        // 1. Removable disk with 2 partitions (one mounted with space in path)
        let sdb = sys_block.join("sdb");
        fs::create_dir_all(sdb.join("device")).unwrap();
        fs::write(sdb.join("removable"), "1\n").unwrap();
        fs::write(sdb.join("size"), "62500000\n").unwrap();
        fs::write(sdb.join("device/vendor"), "SanDisk\n").unwrap();
        fs::write(sdb.join("device/model"), "Ultra\n").unwrap();

        let sdb1 = sdb.join("sdb1");
        fs::create_dir_all(&sdb1).unwrap();
        fs::write(sdb1.join("size"), "20000000\n").unwrap(); // ~10 GB

        let sdb2 = sdb.join("sdb2");
        fs::create_dir_all(&sdb2).unwrap();
        fs::write(sdb2.join("size"), "42500000\n").unwrap(); // ~22 GB

        // 2. Non-removable disk without usb link -> ignored
        let sda = sys_block.join("sda");
        fs::create_dir_all(sda.join("device")).unwrap();
        fs::write(sda.join("removable"), "0\n").unwrap();
        fs::write(sda.join("size"), "100000000\n").unwrap();
        fs::write(sda.join("device/vendor"), "Samsung\n").unwrap();
        fs::write(sda.join("device/model"), "SSD\n").unwrap();

        // 3. Loop device -> ignored
        let loop0 = sys_block.join("loop0");
        fs::create_dir_all(&loop0).unwrap();
        fs::write(loop0.join("removable"), "1\n").unwrap();
        fs::write(loop0.join("size"), "1000000\n").unwrap();

        // 4. Disk without partitions
        let sdc = sys_block.join("sdc");
        fs::create_dir_all(sdc.join("device")).unwrap();
        fs::write(sdc.join("removable"), "1\n").unwrap();
        fs::write(sdc.join("size"), "1000000\n").unwrap(); // 512 MB
        fs::write(sdc.join("device/vendor"), "Kingston\n").unwrap();
        fs::write(sdc.join("device/model"), "DataTraveler\n").unwrap();

        // 5. Disk with size 0 -> ignored
        let sdd = sys_block.join("sdd");
        fs::create_dir_all(&sdd).unwrap();
        fs::write(sdd.join("removable"), "1\n").unwrap();
        fs::write(sdd.join("size"), "0\n").unwrap();

        // Write mounts: /dev/sdb1 mounted with escaped space (\040)
        fs::write(
            &proc_mounts,
            "/dev/sdb1 /media/USB\\040Drive vfat rw,relatime 0 0\n/dev/sda1 / ext4 rw,relatime 0 0\n",
        )
        .unwrap();

        let devices = list_usb_devices_at(&sys_block, &proc_mounts);

        // Expect exactly 3 devices: sdb1, sdb2, and sdc
        assert_eq!(devices.len(), 3);

        // sdb1
        assert_eq!(devices[0].name, "SanDisk Ultra");
        assert_eq!(devices[0].device, "/dev/sdb1");
        assert_eq!(devices[0].size, "10 GB");
        assert!(devices[0].mounted);
        assert_eq!(devices[0].mount_point, Some("/media/USB Drive".to_string()));

        // sdb2
        assert_eq!(devices[1].name, "SanDisk Ultra");
        assert_eq!(devices[1].device, "/dev/sdb2");
        assert_eq!(devices[1].size, "22 GB");
        assert!(!devices[1].mounted);
        assert_eq!(devices[1].mount_point, None);

        // sdc (no partitions)
        assert_eq!(devices[2].name, "Kingston DataTraveler");
        assert_eq!(devices[2].device, "/dev/sdc");
        assert_eq!(devices[2].size, "512 MB");
        assert!(!devices[2].mounted);
        assert_eq!(devices[2].mount_point, None);
    }

    #[test]
    fn test_usb_detection_via_usb_device_link() {
        let (_guard, sys_block, proc_mounts) = create_test_env();

        // Non-removable flag (removable = 0), but device link target contains /usb
        let sde = sys_block.join("sde");
        fs::create_dir_all(&sde).unwrap();
        fs::write(sde.join("removable"), "0\n").unwrap();
        fs::write(sde.join("size"), "2000000\n").unwrap();

        // Create a symlink named device pointing to a path containing /usb
        let target_dir = sys_block.parent().unwrap().join("devices/pci0000:00/usb2/2-1");
        fs::create_dir_all(&target_dir).unwrap();
        #[cfg(unix)]
        std::os::unix::fs::symlink(&target_dir, sde.join("device")).unwrap();

        let devices = list_usb_devices_at(&sys_block, &proc_mounts);
        assert_eq!(devices.len(), 1);
        assert_eq!(devices[0].device, "/dev/sde");
        assert_eq!(devices[0].name, "sde"); // fallback to block name when vendor/model empty
    }

    #[test]
    fn test_dev_path_to_udisks_object_path() {
        assert_eq!(
            dev_path_to_udisks_object_path("/dev/sdb1").unwrap(),
            "/org/freedesktop/UDisks2/block_devices/sdb1"
        );
        assert_eq!(
            dev_path_to_udisks_object_path("/dev/nvme0n1p2").unwrap(),
            "/org/freedesktop/UDisks2/block_devices/nvme0n1p2"
        );
        assert_eq!(
            dev_path_to_udisks_object_path("/dev/disk_a-1").unwrap(),
            "/org/freedesktop/UDisks2/block_devices/disk_a-1"
        );

        for invalid in [
            "",
            "sdb1",
            "/dev/",
            "/dev/.",
            "/dev/..",
            "/dev/../etc/passwd",
            "/dev/sdb1;rm",
            "/dev/sdb/1",
            "/dev/sdb 1",
            "/dev/sdb$1",
        ] {
            assert!(
                dev_path_to_udisks_object_path(invalid).is_err(),
                "expected error for invalid device path: {invalid:?}"
            );
        }

        // Validation must fail fast before touching D-Bus
        assert!(UsbService::mount("/dev/../etc/passwd").is_err());
        assert!(UsbService::unmount("sdb1").is_err());
        assert!(UsbService::power_off("/dev/sdb1;rm").is_err());
    }
}
