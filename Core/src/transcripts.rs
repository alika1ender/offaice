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
#[derive(Default)]
struct Cursor {
    identity: Option<(u64, u64)>,
    offset: u64,
}
fn read(p: &Path, cursor: &mut Cursor) -> Vec<Event> {
    let mut events = vec![];
    let Ok(file) = fs::File::open(p) else {
        return events;
    };
    use std::os::unix::fs::MetadataExt;
    let Ok(meta) = file.metadata() else {
        return events;
    };
    let identity = (meta.dev(), meta.ino());
    let pos = &mut cursor.offset;
    if cursor.identity != Some(identity) || meta.len() < *pos {
        cursor.identity = Some(identity);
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
extern "C" {
    fn kill(pid: i32, signal: i32) -> i32;
}
/// Signal 0 only checks that the process exists.
fn alive(pid: u64) -> bool {
    i32::try_from(pid).is_ok_and(|p| p > 0 && unsafe { kill(p, 0) } == 0)
}
pub fn run(app: crate::Handle, root: PathBuf) {
    let projects = root.join("projects");
    let sessions = root.join("sessions");
    let (tx, rx) = mpsc::channel();
    let errors = app.clone();
    let setup = || -> notify::Result<_> {
        let mut watcher =
            notify::recommended_watcher(move |r: notify::Result<notify::Event>| match r {
                Ok(ev) => {
                    for p in ev.paths {
                        let _ = tx.send(p);
                    }
                }
                Err(e) => errors.settings(Some(format!("İzleme hatası: {e}"))),
            })?;
        for (path, mode) in [
            (&projects, RecursiveMode::Recursive),
            (&sessions, RecursiveMode::NonRecursive),
        ] {
            fs::create_dir_all(path)?;
            watcher.watch(path, mode)?;
        }
        Ok(watcher)
    };
    let _watcher = match setup() {
        Ok(w) => w,
        Err(e) => {
            app.settings(Some(format!("İzleme başlatılamadı: {e}")));
            return;
        }
    };
    let mut positions = HashMap::new();
    let mut active = HashSet::new();
    let mut first = true;
    // A crashed process never removes its record, so look again without file events too.
    let pause = std::time::Duration::from_secs(15);
    loop {
        let mut paths = HashSet::new();
        let mut quiet = false;
        if !first {
            match rx.recv_timeout(pause) {
                Ok(p) => {
                    paths.insert(p);
                    std::thread::sleep(std::time::Duration::from_millis(100));
                    paths.extend(rx.try_iter());
                }
                Err(mpsc::RecvTimeoutError::Timeout) => quiet = true,
                Err(_) => return,
            }
        }
        if first || quiet || paths.iter().any(|p| p.starts_with(&sessions)) {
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
                let pid = v["pid"].as_u64();
                if pid.is_some_and(|p| !alive(p)) {
                    continue;
                }
                ids.insert(id.clone());
                if !active.contains(&id) {
                    // A resumed session keeps its id and is read again from the start.
                    app.store.lock().unwrap().closed.remove(&id);
                    for d in files(&projects) {
                        if id.contains('/') {
                            continue;
                        }
                        let f = d.join(format!("{id}.jsonl"));
                        if f.is_file() && !f.is_symlink() {
                            positions.remove(&f);
                            dispatch(
                                &app,
                                read(&f, positions.entry(f.clone()).or_default()),
                                false,
                            );
                        }
                    }
                }
                let host = Kind::Host(
                    pid.unwrap_or(0) as u32,
                    s(&v, "name").into(),
                    s(&v, "entrypoint").into(),
                );
                let status = match s(&v, "status") {
                    "waiting" => Some(Kind::Wait("Claude Code yanıtını bekliyor".into())),
                    "busy" | "running" if !active.contains(&id) => Some(Kind::Thinking),
                    // Also covers turns the user interrupted, which fire no Stop hook.
                    "idle" => Some(Kind::Idle(true)),
                    _ if !active.contains(&id) => Some(Kind::Idle(true)),
                    _ => None,
                };
                let ts = v["statusUpdatedAt"].as_i64().unwrap_or(now() * 1000) / 1000;
                dispatch(
                    &app,
                    std::iter::once(host)
                        .chain(status)
                        .map(|kind| Event {
                            id: id.clone(),
                            cwd: s(&v, "cwd").into(),
                            ts,
                            kind,
                            parent: String::new(),
                        })
                        .collect(),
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
            if app.store.lock().unwrap().prune(&active) {
                app.refresh();
            }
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
    let count = |pos: &mut Cursor| {
        let events = read(&path, pos);
        events.iter().filter(|e| matches!(e.kind, Kind::Prompt(_))).count()
    };
    let mut pos = Cursor::default();
    let line = r#"{"sessionId":"a","type":"user","message":{"content":"hello"}}"#;
    write!(f, "{line}").unwrap();
    assert!(read(&path, &mut pos).is_empty());
    writeln!(f).unwrap();
    assert_eq!(count(&mut pos), 1);
    assert!(read(&path, &mut pos).is_empty());
    writeln!(f, "{line}").unwrap();
    assert_eq!(count(&mut pos), 1);
    let replacement = path.with_extension("new");
    fs::write(&replacement, format!("{line}\n{line}\n")).unwrap();
    fs::rename(replacement, &path).unwrap();
    assert_eq!(count(&mut pos), 2);
    fs::remove_file(path).unwrap();
}
