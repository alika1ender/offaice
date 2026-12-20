use serde_json::{json, Value};
use std::{fs, io::Write, os::unix::fs::OpenOptionsExt, path::Path};
const EVENTS: &[&str] = &[
    "SessionStart",
    "UserPromptSubmit",
    "PreToolUse",
    "PostToolUse",
    "PostToolUseFailure",
    "Notification",
    "SubagentStart",
    "SubagentStop",
    "Stop",
    "SessionEnd",
];
const CMD: &str = r#"curl -q -s -m 1 --noproxy '*' --config "$HOME/.pixel-office/endpoint" --data-binary @- >/dev/null 2>&1 || true"#;
pub fn save(path: &Path, data: &[u8]) -> std::io::Result<()> {
    let tmp = path.with_extension(uuid::Uuid::new_v4().to_string());
    let mut f = fs::OpenOptions::new()
        .create_new(true)
        .write(true)
        .mode(0o600)
        .open(&tmp)?;
    f.write_all(data)?;
    f.sync_all()?;
    fs::rename(tmp, path)
}
fn entry(event: &str) -> Value {
    let mut v = json!({"hooks":[{"type":"command","command":CMD,"async":true,"timeout":2}]});
    if event == "Notification" {
        v["matcher"] = json!("permission_prompt|idle_prompt|elicitation_dialog|agent_needs_input")
    }
    v
}
pub fn installed(path: &Path) -> bool {
    let Ok(s) = fs::read(path) else { return false };
    let Ok(v) = serde_json::from_slice::<Value>(&s) else {
        return false;
    };
    EVENTS.iter().all(|k| {
        v["hooks"][*k]
            .as_array()
            .is_some_and(|a| a.contains(&entry(k)))
    })
}
pub fn change(path: &Path, on: bool) -> Result<(), Box<dyn std::error::Error>> {
    if path.is_symlink() {
        return Err("Sembolik bağlantılı ayarlar otomatik değiştirilemez".into());
    }
    let old = match fs::read(path) {
        Ok(b) => Some(b),
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => None,
        Err(e) => return Err(e.into()),
    };
    let mut v: Value = serde_json::from_slice(old.as_deref().unwrap_or(b"{}"))?;
    let before = v.clone();
    let hooks = v
        .as_object_mut()
        .ok_or("settings.json geçersiz")?
        .entry("hooks")
        .or_insert(json!({}))
        .as_object_mut()
        .ok_or("hooks geçersiz")?;
    for &k in EVENTS {
        if !on && !hooks.contains_key(k) {
            continue;
        }
        let a = hooks
            .entry(k)
            .or_insert(json!([]))
            .as_array_mut()
            .ok_or("hook listesi geçersiz")?;
        let n = a.len();
        a.retain(|x| x != &entry(k));
        if on {
            a.push(entry(k))
        } else if n > 0 && a.is_empty() {
            hooks.remove(k);
        }
    }
    if hooks.is_empty() {
        v.as_object_mut().unwrap().remove("hooks");
    }
    if v == before {
        return Ok(());
    }
    fs::create_dir_all(path.parent().unwrap())?;
    if let Some(b) = old {
        save(
            &path.with_extension(format!(
                "json.pixel-office-{}.bak",
                chrono::Utc::now().timestamp_millis()
            )),
            &b,
        )?;
        if fs::read(path)? != b {
            return Err("Ayarlar değişti, yeniden dene".into());
        }
    }
    save(path, &serde_json::to_vec_pretty(&v)?)?;
    Ok(())
}
#[test]
fn reversible() {
    let dir = std::env::temp_dir().join(uuid::Uuid::new_v4().to_string());
    let p = dir.join("settings.json");
    fs::create_dir(&dir).unwrap();
    let v = json!({"theme":"dark","hooks":{"Stop":[{"hooks":[{"command":"echo ok"}]}]}});
    save(&p, v.to_string().as_bytes()).unwrap();
    change(&p, true).unwrap();
    change(&p, true).unwrap();
    assert!(installed(&p));
    assert_eq!(fs::read_dir(&dir).unwrap().count(), 2);
    change(&p, false).unwrap();
    assert_eq!(
        serde_json::from_slice::<Value>(&fs::read(p).unwrap()).unwrap(),
        v
    );
    fs::remove_dir_all(dir).unwrap()
}
