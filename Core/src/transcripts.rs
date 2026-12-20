use crate::{dispatch, state::*};
use notify::{RecursiveMode, Watcher};
use serde_json::Value;
use std::{
    collections::{HashMap, HashSet},
    fs,
    io::{BufRead, BufReader, Seek, SeekFrom},
    path::{Path, PathBuf},
    sync::mpsc,
};
fn files(p: &Path) -> impl Iterator<Item = PathBuf> {
    fs::read_dir(p)
        .into_iter()
        .flatten()
        .flatten()
        .map(|e| e.path())
        .filter(|p| !p.is_symlink())
}
fn sub_id(p: &Path) -> Option<&str> {
    if p.parent()?.file_name()? != "subagents" {
        return None;
    }
    p.file_stem()?.to_str()?.strip_prefix("agent-")
}
fn read(p: &Path, pos: &mut u64) -> Vec<Event> {
    let mut events = vec![];
    let Ok(file) = fs::File::open(p) else {
        return events;
    };
    if file.metadata().is_ok_and(|m| m.len() < *pos) {
        *pos = 0
    }
    let mut r = BufReader::new(file);
    if r.seek(SeekFrom::Start(*pos)).is_err() {
        return events;
    }
    let mut line = vec![];
    while let Ok(n) = r.read_until(b'\n', &mut line) {
        if n == 0 || !line.ends_with(b"\n") {
            break;
        }
        *pos += n as u64;
        if let Ok(mut v) = serde_json::from_slice::<Value>(&line) {
            if let Some(id) = sub_id(p) {
                if !v.is_object() {
                    line.clear();
                    continue;
                }
                v["isSidechain"] = Value::Bool(false);
                let parent = s(&v, "sessionId").to_owned();
                let key = format!("{parent}/{id}");
                v["sessionId"] = Value::String(key);
                for mut e in Claude::parse(&v, false) {
                    e.parent = parent.clone();
                    events.push(e);
                }
                line.clear();
                continue;
            }
            events.extend(Claude::parse(&v, false))
        }
        line.clear()
    }
    events
}
pub fn run(app: crate::Handle, root: PathBuf) {
    let projects = root.join("projects");
    let sessions = root.join("sessions");
    let (tx, rx) = mpsc::channel();
    let Ok(mut watcher) = notify::recommended_watcher(move |r: notify::Result<notify::Event>| {
        if let Ok(ev) = r {
            for p in ev.paths {
                let _ = tx.send(p);
            }
        }
    }) else {
        return;
    };
    let _ = fs::create_dir_all(&projects);
    let _ = watcher.watch(&projects, RecursiveMode::Recursive);
    let _ = fs::create_dir_all(&sessions);
    let _ = watcher.watch(&sessions, RecursiveMode::NonRecursive);
    let mut positions = HashMap::new();
    let mut active = HashSet::new();
    let mut first = true;
    loop {
        let mut paths = HashSet::new();
        if !first {
            let Ok(p) = rx.recv() else { return };
            paths.insert(p);
            std::thread::sleep(std::time::Duration::from_millis(100));
            paths.extend(rx.try_iter());
        }
        if first || paths.iter().any(|p| p.starts_with(&sessions)) {
            let mut ids = HashSet::new();
            for p in files(&sessions) {
                let Some(v) = fs::read(p)
                    .ok()
                    .and_then(|b| serde_json::from_slice::<Value>(&b).ok())
                else {
                    continue;
                };
                let id = s(&v, "sessionId").to_string();
                if id.is_empty() {
                    continue;
                }
                if let Some(pid) = v["pid"].as_u64() {
                    if !std::process::Command::new("/bin/kill")
                        .args(["-0", &pid.to_string()])
                        .output()
                        .is_ok_and(|o| o.status.success())
                    {
                        continue;
                    }
                }
                ids.insert(id.clone());
                if !active.contains(&id) {
                    for d in files(&projects) {
                        if id.contains('/') {
                            continue;
                        }
                        let f = d.join(format!("{id}.jsonl"));
                        if f.is_file() && !f.is_symlink() {
                            dispatch(
                                &app,
                                read(&f, positions.entry(f.clone()).or_default()),
                                false,
                            );
                        }
                    }
                }
                let kind = match s(&v, "status") {
                    "waiting" => Kind::Wait("Claude Code yanıtını bekliyor".into()),
                    "busy" | "running" if !active.contains(&id) => Kind::Thinking,
                    _ if !active.contains(&id) => Kind::Idle,
                    _ => continue,
                };
                dispatch(
                    &app,
                    vec![Event {
                        id,
                        cwd: s(&v, "cwd").into(),
                        ts: v["statusUpdatedAt"].as_i64().unwrap_or(now() * 1000) / 1000,
                        kind,
                        parent: String::new(),
                    }],
                    !first,
                );
            }
            for id in active.difference(&ids) {
                dispatch(
                    &app,
                    vec![Event {
                        id: id.clone(),
                        cwd: String::new(),
                        ts: now(),
                        kind: Kind::End,
                        parent: String::new(),
                    }],
                    false,
                )
            }
            active = ids;
        }
        if first && active.is_empty() {
            for d in files(&projects) {
                for p in files(&d) {
                    if p.metadata()
                        .ok()
                        .and_then(|m| m.modified().ok())
                        .and_then(|t| t.elapsed().ok())
                        .is_some_and(|t| t.as_secs() < 900)
                    {
                        paths.insert(p);
                    }
                }
            }
        }
        for p in paths {
            if p.extension().is_some_and(|x| x == "jsonl")
                && (p.parent().and_then(Path::parent) == Some(&projects)
                    || (!first
                        && sub_id(&p).is_some()
                        && p.ancestors().nth(4) == Some(projects.as_path())))
                && !p.is_symlink()
            {
                dispatch(
                    &app,
                    read(&p, positions.entry(p.clone()).or_default()),
                    !first,
                );
            }
        }
        first = false;
    }
}
#[test]
fn incremental_read() {
    use std::io::Write;
    let path = std::env::temp_dir().join(uuid::Uuid::new_v4().to_string());
    let mut f = fs::File::create(&path).unwrap();
    let mut pos = 0;
    let line = r#"{"sessionId":"a","type":"user","message":{"content":"hello"}}"#;
    write!(f, "{line}").unwrap();
    assert!(read(&path, &mut pos).is_empty());
    writeln!(f).unwrap();
    assert_eq!(read(&path, &mut pos).len(), 1);
    assert!(read(&path, &mut pos).is_empty());
    writeln!(f, "{line}").unwrap();
    assert_eq!(read(&path, &mut pos).len(), 1);
    fs::remove_file(path).unwrap();
}
