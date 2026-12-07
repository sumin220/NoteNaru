use aes_gcm::{
    aead::{Aead, KeyInit},
    Aes256Gcm, Nonce,
};
use base64::{engine::general_purpose::STANDARD, Engine};
use rand::RngCore;
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use std::{
    collections::VecDeque,
    fs,
    io::{Read, Write},
    net::{TcpListener, TcpStream, ToSocketAddrs},
    path::PathBuf,
    sync::{
        atomic::{AtomicBool, Ordering},
        Arc, Mutex,
    },
    time::Duration,
};

uniffi::setup_scaffolding!();
mod pairing;
const MAX_FRAME: usize = 384 * 1024 * 1024; // Defensive allocation limit, not an acceptance target.
#[derive(Debug, thiserror::Error, uniffi::Error)]
pub enum RelayError {
    #[error("{reason}")]
    Failure { reason: String },
}
type Result<T> = std::result::Result<T, RelayError>;
fn err(e: impl std::fmt::Display) -> RelayError {
    RelayError::Failure {
        reason: e.to_string(),
    }
}
#[derive(Clone, Debug, Default, Serialize, Deserialize, uniffi::Record)]
pub struct Transfer {
    pub id: String,
    pub name: String,
    pub kind: String,
    pub sha256: String,
    pub path: String,
    pub state: String,
    pub message: String,
    pub bytes: u64,
    #[serde(default)]
    pub accessibility_ready: bool,
}
#[derive(Serialize, Deserialize)]
struct Request {
    action: String,
    id: String,
    name: String,
    kind: String,
    digest: String,
    data: String,
}
#[derive(Serialize, Deserialize)]
struct Response {
    ok: bool,
    message: String,
    transfer: Transfer,
}
fn key(value: &str) -> Result<Vec<u8>> {
    let bytes = hex::decode(value).map_err(err)?;
    if bytes.len() != 32 {
        return Err(err("연결 키는 64자리여야 합니다"));
    }
    Ok(bytes)
}
#[uniffi::export]
pub fn new_pairing_key() -> String {
    let mut b = [0u8; 32];
    rand::thread_rng().fill_bytes(&mut b);
    hex::encode(b)
}
#[uniffi::export]
pub fn fingerprint(path: String) -> Result<String> {
    Ok(hex::encode(Sha256::digest(fs::read(path).map_err(err)?)))
}
fn seal(data: &[u8], secret: &[u8]) -> Result<Vec<u8>> {
    let mut nonce = [0u8; 12];
    rand::thread_rng().fill_bytes(&mut nonce);
    let cipher = Aes256Gcm::new_from_slice(secret).map_err(err)?;
    let mut frame = nonce.to_vec();
    frame.extend(
        cipher
            .encrypt(Nonce::from_slice(&nonce), data)
            .map_err(|_| err("암호화 실패"))?,
    );
    Ok(frame)
}
fn open(frame: &[u8], secret: &[u8]) -> Result<Vec<u8>> {
    if frame.len() < 28 {
        return Err(err("잘린 암호화 프레임"));
    }
    Aes256Gcm::new_from_slice(secret)
        .map_err(err)?
        .decrypt(Nonce::from_slice(&frame[..12]), &frame[12..])
        .map_err(|_| err("연결 키가 다르거나 전송이 손상되었습니다"))
}
#[derive(Clone, Default, uniffi::Record)]
pub struct SendProgress {
    pub sent_bytes: u64,
    pub total_bytes: u64,
}
static PROGRESS: Mutex<VecDeque<(String, SendProgress)>> = Mutex::new(VecDeque::new());
#[uniffi::export]
pub fn send_progress(transfer_id: String) -> SendProgress {
    PROGRESS
        .lock()
        .unwrap()
        .iter()
        .find(|(id, _)| id == &transfer_id)
        .map(|(_, p)| p.clone())
        .unwrap_or_default()
}
fn update_progress(id: &str, sent_bytes: u64, total_bytes: u64) {
    let mut progress = PROGRESS.lock().unwrap();
    let value = SendProgress {
        sent_bytes,
        total_bytes,
    };
    if let Some((_, previous)) = progress.iter_mut().find(|(key, _)| key == id) {
        *previous = value;
    } else {
        progress.push_back((id.into(), value));
        while progress.len() > 32 {
            progress.pop_front();
        }
    }
}
fn write_frame(stream: &mut TcpStream, data: &[u8], secret: &[u8]) -> Result<()> {
    let frame = seal(data, secret)?;
    if frame.len() > MAX_FRAME {
        return Err(err("현재 구현의 메모리 보호 상한을 초과했습니다"));
    }
    stream
        .write_all(&(frame.len() as u32).to_be_bytes())
        .map_err(err)?;
    for chunk in frame.chunks(65536) {
        stream.write_all(chunk).map_err(err)?;
    }
    Ok(())
}
fn read_frame(stream: &mut TcpStream, secret: &[u8]) -> Result<Vec<u8>> {
    let mut len = [0u8; 4];
    stream.read_exact(&mut len).map_err(err)?;
    read_frame_body(stream, secret, len)
}
fn read_frame_body(stream: &mut TcpStream, secret: &[u8], len: [u8; 4]) -> Result<Vec<u8>> {
    let size = u32::from_be_bytes(len) as usize;
    if !(28..=MAX_FRAME).contains(&size) {
        return Err(err("유효하지 않은 프레임 길이"));
    }
    let mut frame = vec![0; size];
    stream.read_exact(&mut frame).map_err(err)?;
    open(&frame, secret)
}
fn call(address: &str, secret: &str, req: Request) -> Result<Transfer> {
    let key = key(secret)?;
    let addr = address
        .to_socket_addrs()
        .map_err(err)?
        .next()
        .ok_or_else(|| err("태블릿 주소를 확인하세요"))?;
    let mut stream = TcpStream::connect_timeout(&addr, Duration::from_secs(8))
        .map_err(|e| err(format!("같은 Wi-Fi·태블릿 연결·방화벽을 확인하세요: {e}")))?;
    stream
        .set_read_timeout(Some(Duration::from_secs(60)))
        .map_err(err)?;
    stream
        .set_write_timeout(Some(Duration::from_secs(60)))
        .map_err(err)?;
    let payload = serde_json::to_vec(&req).map_err(err)?;
    if req.action == "send" {
        let frame = seal(&payload, &key)?;
        if frame.len() > MAX_FRAME {
            return Err(err("현재 구현의 메모리 보호 상한을 초과했습니다"));
        }
        let total = frame.len() as u64;
        update_progress(&req.id, 0, total);
        stream
            .write_all(&(frame.len() as u32).to_be_bytes())
            .map_err(err)?;
        let mut written = 0u64;
        for chunk in frame.chunks(65536) {
            stream.write_all(chunk).map_err(err)?;
            written += chunk.len() as u64;
            update_progress(&req.id, written, total);
        }
    } else {
        write_frame(&mut stream, &payload, &key)?;
    }
    let response: Response =
        serde_json::from_slice(&read_frame(&mut stream, &key)?).map_err(err)?;
    if !response.ok {
        return Err(err(response.message));
    }
    Ok(response.transfer)
}
#[uniffi::export]
pub fn send_file(
    address: String,
    pairing_key: String,
    path: String,
    transfer_id: String,
) -> Result<Transfer> {
    if !valid_id(&transfer_id) {
        return Err(err("잘못된 전송 ID"));
    }
    let data = fs::read(&path).map_err(err)?;
    let kind = detect(&data)?.to_string();
    call(
        &address,
        &pairing_key,
        Request {
            action: "send".into(),
            id: transfer_id,
            name: PathBuf::from(&path)
                .file_name()
                .ok_or_else(|| err("파일 이름 없음"))?
                .to_string_lossy()
                .into(),
            kind,
            digest: hex::encode(Sha256::digest(&data)),
            data: STANDARD.encode(data),
        },
    )
}
#[uniffi::export]
pub fn remote_status(address: String, pairing_key: String) -> Result<Transfer> {
    call(
        &address,
        &pairing_key,
        Request {
            action: "status".into(),
            id: String::new(),
            name: String::new(),
            kind: String::new(),
            digest: String::new(),
            data: String::new(),
        },
    )
}
#[uniffi::export]
pub fn resolve_remote(
    address: String,
    pairing_key: String,
    transfer_id: String,
) -> Result<Transfer> {
    call(
        &address,
        &pairing_key,
        Request {
            action: "resolve".into(),
            id: transfer_id,
            name: String::new(),
            kind: String::new(),
            digest: String::new(),
            data: String::new(),
        },
    )
}
fn detect(data: &[u8]) -> Result<&'static str> {
    if data.starts_with(b"%PDF-") {
        Ok("pdf")
    } else if data.starts_with(b"\x89PNG\r\n\x1a\n") {
        Ok("png")
    } else if data.starts_with(b"\xff\xd8\xff") {
        Ok("jpg")
    } else {
        Err(err("PNG·JPEG 사진 또는 원본 PDF를 선택하세요"))
    }
}
fn valid_id(id: &str) -> bool {
    (8..=80).contains(&id.len()) && id.bytes().all(|b| b.is_ascii_alphanumeric() || b == b'-')
}
#[derive(uniffi::Object)]
pub struct Relay {
    directory: PathBuf,
    current: Mutex<Transfer>,
    stopped: AtomicBool,
    accessibility_ready: AtomicBool,
    pairing: Mutex<Option<pairing::PairingWindow>>,
}
#[uniffi::export]
impl Relay {
    #[uniffi::constructor]
    pub fn new(directory: String) -> Result<Arc<Self>> {
        let directory = PathBuf::from(directory);
        fs::create_dir_all(&directory).map_err(err)?;
        let state_file = directory.join("queue.json");
        // Fail closed on corrupt state: a previously inserted file must never silently retry.
        let mut current: Transfer = if state_file.exists() {
            serde_json::from_slice(&fs::read(state_file).map_err(err)?).map_err(err)?
        } else {
            Transfer::default()
        };
        if current.state == "preparing" {
            current.state = "received".into();
        }
        if current.state == "inserting" {
            current.state = "interrupted_review_required".into();
            current.message = "삽입 중 중단됨. 중복 방지를 위해 자동 재시도하지 않습니다".into();
        }
        let relay = Arc::new(Self {
            directory,
            current: Mutex::new(current),
            stopped: AtomicBool::new(false),
            accessibility_ready: AtomicBool::new(false),
            pairing: Mutex::new(None),
        });
        relay.persist(&relay.current.lock().unwrap())?;
        Ok(relay)
    }
    pub fn status(&self) -> Transfer {
        let mut t = self.current.lock().unwrap().clone();
        t.accessibility_ready = self.accessibility_ready.load(Ordering::Relaxed);
        t
    }
    pub fn set_accessibility_ready(&self, ready: bool) {
        self.accessibility_ready.store(ready, Ordering::Relaxed);
    }
    /// Explicit acknowledgement; never automatically retries an uncertain insertion.
    pub fn resolve(&self, id: String) -> Result<()> {
        let mut t = self.current.lock().unwrap();
        if t.id != id
            || !matches!(
                t.state.as_str(),
                "received"
                    | "ready"
                    | "failed_review_required"
                    | "interrupted_review_required"
                    | "returned_review_required"
            )
        {
            return Err(err(
                "현재 전송을 확인한 뒤 해제하세요. 삽입 진행 중에는 해제할 수 없습니다",
            ));
        }
        let mut next = t.clone();
        next.state = "resolved".into();
        next.message = "사용자가 결과를 확인하고 전송을 해제했습니다".into();
        self.persist(&next)?;
        fs::write(
            self.directory.join(format!("{}.json", id)),
            serde_json::to_vec(&next).map_err(err)?,
        )
        .map_err(err)?;
        *t = next;
        Ok(())
    }
    pub fn mark(&self, id: String, state: String, message: String) -> Result<()> {
        let mut t = self.current.lock().unwrap();
        if t.id != id {
            return Err(err("다른 전송의 상태 변경 거부"));
        }
        let allowed = matches!(
            (t.state.as_str(), state.as_str()),
            ("received", "preparing")
                | ("preparing", "ready")
                | ("preparing", "failed_review_required")
                | ("received", "ready")
                | ("received", "failed_review_required")
                | ("ready", "inserting")
                | ("inserting", "returned_review_required")
                | ("inserting", "failed_review_required")
                | ("returned_review_required", "display_confirmed_by_user")
        );
        if !allowed {
            return Err(err("허용하지 않은 상태 전이 / 중복 삽입 차단"));
        }
        let previous = t.clone();
        t.state = state;
        t.message = message;
        if let Err(e) = self.persist(&t) {
            *t = previous;
            return Err(e);
        }
        Ok(())
    }
    pub fn start(self: Arc<Self>, port: u16, pairing_key: String) -> Result<()> {
        let secret = key(&pairing_key)?;
        let listener = TcpListener::bind(("0.0.0.0", port)).map_err(err)?;
        self.start_on(listener, secret)
    }
    pub fn stop(&self) {
        self.stopped.store(true, Ordering::Relaxed);
    }
}
impl Relay {
    fn start_on(self: Arc<Self>, listener: TcpListener, secret: Vec<u8>) -> Result<()> {
        listener.set_nonblocking(true).map_err(err)?;
        std::thread::spawn(move || {
            while !self.stopped.load(Ordering::Relaxed) {
                match listener.accept() {
                    Ok((mut stream, _)) => {
                        if stream.set_nonblocking(false).is_err() {
                            continue;
                        }
                        let _ = stream.set_read_timeout(Some(Duration::from_secs(30)));
                        let _ = stream.set_write_timeout(Some(Duration::from_secs(30)));
                        let mut prefix = [0u8; 4];
                        if stream.read_exact(&mut prefix).is_err() {
                            continue;
                        }
                        if prefix == pairing::MAGIC {
                            let _ = stream.set_read_timeout(Some(Duration::from_secs(5)));
                            let _ = stream.set_write_timeout(Some(Duration::from_secs(5)));
                            if let Err(_error) = pairing::serve(&self, &mut stream, &secret) {
                                #[cfg(test)]
                                eprintln!("Pairing rejected: {_error}");
                                let _ = stream.write_all(&0u16.to_be_bytes());
                            }
                            continue;
                        }
                        let result = read_frame_body(&mut stream, &secret, prefix)
                            .and_then(|b| serde_json::from_slice::<Request>(&b).map_err(err))
                            .and_then(|r| self.accept(r));
                        let response = match result {
                            Ok(t) => Response {
                                ok: true,
                                message: String::new(),
                                transfer: t,
                            },
                            Err(e) => Response {
                                ok: false,
                                message: e.to_string(),
                                transfer: Transfer::default(),
                            },
                        };
                        if let Ok(bytes) = serde_json::to_vec(&response) {
                            let _ = write_frame(&mut stream, &bytes, &secret);
                        }
                    }
                    Err(_) => std::thread::sleep(Duration::from_millis(100)),
                }
            }
        });
        Ok(())
    }
    fn persist(&self, t: &Transfer) -> Result<()> {
        let tmp = self.directory.join("queue.tmp");
        fs::write(&tmp, serde_json::to_vec(t).map_err(err)?).map_err(err)?;
        fs::rename(tmp, self.directory.join("queue.json")).map_err(err)
    }
    fn accept(&self, request: Request) -> Result<Transfer> {
        if request.action == "status" {
            return Ok(self.status());
        }
        if request.action == "resolve" {
            self.resolve(request.id)?;
            return Ok(self.status());
        }
        if request.action != "send" || !valid_id(&request.id) {
            return Err(err("잘못된 요청"));
        }
        let mut current = self.current.lock().unwrap();
        if current.id == request.id {
            if current.sha256 != request.digest {
                return Err(err("동일 ID에 다른 파일 거부"));
            }
            return Ok(current.clone());
        }
        // Persistent receipts prevent a historical retry from reinserting after the queue advances.
        let receipt = self.directory.join(format!("{}.json", request.id));
        if receipt.exists() {
            let previous: Transfer =
                serde_json::from_slice(&fs::read(receipt).map_err(err)?).map_err(err)?;
            if previous.sha256 != request.digest {
                return Err(err("과거 전송 ID에 다른 파일 거부"));
            }
            return Ok(previous);
        }
        if !current.id.is_empty()
            && !matches!(
                current.state.as_str(),
                "resolved" | "display_confirmed_by_user" | "returned_review_required"
            )
        {
            return Err(err(
                "태블릿에 처리 중인 파일이 있습니다. 삽입 또는 오류 상태를 먼저 확인하세요",
            ));
        }
        let bytes = STANDARD.decode(request.data).map_err(err)?;
        let kind = detect(&bytes)?;
        if kind != request.kind || hex::encode(Sha256::digest(&bytes)) != request.digest {
            return Err(err("파일 종류 또는 SHA-256 불일치"));
        }
        let name = format!("NoteNaru-{}.{}", request.id, kind);
        let path = self.directory.join(&name);
        fs::write(path.with_extension("part"), &bytes).map_err(err)?;
        fs::rename(path.with_extension("part"), &path).map_err(err)?;
        let t = Transfer {
            id: request.id,
            name,
            kind: kind.into(),
            sha256: request.digest,
            path: path.to_string_lossy().into(),
            state: "received".into(),
            message: format!("{} 수신 완료, 삽입 준비 중", request.name),
            bytes: bytes.len() as u64,
            accessibility_ready: self.accessibility_ready.load(Ordering::Relaxed),
        };
        // Retire only on a new explicit send. Preserve the observed terminal
        // state for historical retries; they must never replace the live queue.
        if !current.id.is_empty() {
            fs::write(
                self.directory.join(format!("{}.json", current.id)),
                serde_json::to_vec(&*current).map_err(err)?,
            )
            .map_err(err)?;
        }
        self.persist(&t)?;
        fs::write(receipt, serde_json::to_vec(&t).map_err(err)?).map_err(err)?;
        *current = t.clone();
        Ok(t)
    }
}
#[cfg(test)]
mod tests {
    use super::*;
    fn request(id: &str, data: &[u8]) -> Request {
        Request {
            action: "send".into(),
            id: id.into(),
            name: "source.pdf".into(),
            kind: "pdf".into(),
            digest: hex::encode(Sha256::digest(data)),
            data: STANDARD.encode(data),
        }
    }
    #[test]
    fn authenticated_encryption_rejects_tamper_and_wrong_key() {
        let secret = key(&new_pairing_key()).unwrap();
        let frame = seal(b"original PDF", &secret).unwrap();
        assert_eq!(open(&frame, &secret).unwrap(), b"original PDF");
        assert!(open(&frame, &[0; 32]).is_err());
        let mut tampered = frame;
        tampered[15] ^= 1;
        assert!(open(&tampered, &secret).is_err());
        assert!(open(&[0; 5], &secret).is_err());
    }
    #[test]
    fn queue_integrity_duplicate_and_restart() {
        let d = tempfile::tempdir().unwrap();
        let relay = Relay::new(d.path().to_str().unwrap().into()).unwrap();
        let data = b"%PDF-1.7\noriginal pages";
        let t = relay.accept(request("transfer-1", data)).unwrap();
        assert_eq!(fs::read(&t.path).unwrap(), data);
        assert!(relay.accept(request("transfer-2", data)).is_err());
        assert_eq!(relay.accept(request("transfer-1", data)).unwrap().id, t.id);
        assert!(relay
            .mark(t.id.clone(), "inserting".into(), "".into())
            .is_err());
        relay.mark(t.id.clone(), "ready".into(), "".into()).unwrap();
        relay
            .mark(t.id.clone(), "inserting".into(), "".into())
            .unwrap();
        assert!(relay
            .mark(t.id.clone(), "inserting".into(), "".into())
            .is_err());
        let resumed = Relay::new(d.path().to_str().unwrap().into()).unwrap();
        assert_eq!(resumed.status().state, "interrupted_review_required");
        assert!(resumed.accept(request("transfer-2", data)).is_err());
        relay
            .mark(t.id, "returned_review_required".into(), "".into())
            .unwrap();
        relay.resolve("transfer-1".into()).unwrap();
        relay.accept(request("transfer-2", data)).unwrap();
        relay
            .mark("transfer-2".into(), "ready".into(), "".into())
            .unwrap();
        relay
            .mark("transfer-2".into(), "inserting".into(), "".into())
            .unwrap();
        relay
            .mark(
                "transfer-2".into(),
                "returned_review_required".into(),
                "".into(),
            )
            .unwrap();
        relay.accept(request("transfer-1", data)).unwrap();
        assert_eq!(relay.status().id, "transfer-2");
    }
    #[test]
    fn normal_return_accepts_next_file_after_restart_without_replaying_history() {
        let d = tempfile::tempdir().unwrap();
        let relay = Relay::new(d.path().to_str().unwrap().into()).unwrap();
        let photo = include_bytes!("../../fixtures/notenaru-photo.png");
        let pdf = include_bytes!("../../fixtures/notenaru-original.pdf");
        let mut first = request("photo-01", photo);
        first.kind = "png".into();
        relay.accept(first).unwrap();
        relay
            .mark("photo-01".into(), "ready".into(), "".into())
            .unwrap();
        relay
            .mark("photo-01".into(), "inserting".into(), "".into())
            .unwrap();
        assert!(relay.accept(request("pdf-0002", pdf)).is_err());
        relay
            .mark(
                "photo-01".into(),
                "returned_review_required".into(),
                "".into(),
            )
            .unwrap();
        let resumed = Relay::new(d.path().to_str().unwrap().into()).unwrap();
        let next = resumed.accept(request("pdf-0002", pdf)).unwrap();
        assert_eq!(next.state, "received"); // New explicit send, never automatic insertion.
        assert_eq!(fs::read(&next.path).unwrap(), pdf);
        let mut retry = request("photo-01", photo);
        retry.kind = "png".into();
        let historical = resumed.accept(retry).unwrap();
        assert_eq!(historical.state, "returned_review_required");
        assert_eq!(resumed.status().id, "pdf-0002");
        assert!(resumed
            .mark("photo-01".into(), "inserting".into(), "".into())
            .is_err());
    }
    #[test]
    fn explicit_resolution_recovers_failures_without_replaying_history() {
        for interrupted in [false, true] {
            let d = tempfile::tempdir().unwrap();
            let relay = Relay::new(d.path().to_str().unwrap().into()).unwrap();
            let data = b"%PDF-1.7\noriginal pages";
            relay.accept(request("transfer-1", data)).unwrap();
            if interrupted {
                relay
                    .mark("transfer-1".into(), "ready".into(), "".into())
                    .unwrap();
                relay
                    .mark("transfer-1".into(), "inserting".into(), "".into())
                    .unwrap();
                assert!(relay.resolve("transfer-1".into()).is_err());
            } else {
                relay
                    .mark(
                        "transfer-1".into(),
                        "failed_review_required".into(),
                        "decode failed".into(),
                    )
                    .unwrap();
            }
            let resumed = Relay::new(d.path().to_str().unwrap().into()).unwrap();
            assert!(resumed.accept(request("transfer-2", data)).is_err());
            assert!(resumed.resolve("wrong-id".into()).is_err());
            resumed.resolve("transfer-1".into()).unwrap();
            let resumed = Relay::new(d.path().to_str().unwrap().into()).unwrap();
            resumed.accept(request("transfer-2", data)).unwrap();
            assert_eq!(
                resumed.accept(request("transfer-1", data)).unwrap().state,
                "resolved"
            );
            assert_eq!(resumed.status().id, "transfer-2");
        }
    }
    #[test]
    fn accessibility_state_is_reported_without_losing_pending_file() {
        let d = tempfile::tempdir().unwrap();
        let relay = Relay::new(d.path().to_str().unwrap().into()).unwrap();
        relay.accept(request("transfer-1", b"%PDF-1.7")).unwrap();
        assert!(!relay.status().accessibility_ready);
        relay.set_accessibility_ready(true);
        assert!(relay.status().accessibility_ready);
        assert_eq!(relay.status().state, "received");
        relay.set_accessibility_ready(false);
        assert!(!relay.status().accessibility_ready);
    }
    #[test]
    fn malformed_inputs_and_corrupt_queue_fail_closed() {
        let d = tempfile::tempdir().unwrap();
        let relay = Relay::new(d.path().to_str().unwrap().into()).unwrap();
        assert!(relay.accept(request("../escape", b"%PDF-1.7")).is_err());
        let mut r = request("transfer-1", b"%PDF-1.7");
        r.digest = "wrong".into();
        assert!(relay.accept(r).is_err());
        assert!(detect(b"unknown").is_err());
        assert!(key("00").is_err());
        fs::write(d.path().join("queue.json"), "corrupt").unwrap();
        assert!(Relay::new(d.path().to_str().unwrap().into()).is_err());
    }
    #[test]
    fn encrypted_tcp_original_photo_and_pdf() {
        for (id, bytes, kind) in [
            ("photo-0001", b"\x89PNG\r\n\x1a\noriginal".as_slice(), "png"),
            ("pdf-00001", b"%PDF-1.7\noriginal".as_slice(), "pdf"),
        ] {
            let d = tempfile::tempdir().unwrap();
            let relay = Relay::new(d.path().join("inbox").to_str().unwrap().into()).unwrap();
            let socket = TcpListener::bind("127.0.0.1:0").unwrap();
            let port = socket.local_addr().unwrap().port();
            let secret = new_pairing_key();
            relay
                .clone()
                .start_on(socket, key(&secret).unwrap())
                .unwrap();
            let source = d.path().join("source");
            fs::write(&source, bytes).unwrap();
            let t = send_file(
                format!("127.0.0.1:{port}"),
                secret.clone(),
                source.to_str().unwrap().into(),
                id.into(),
            )
            .unwrap();
            let progress = send_progress(id.into());
            assert!(progress.total_bytes > 0);
            assert_eq!(progress.sent_bytes, progress.total_bytes);
            assert_eq!(send_progress("unrelated".into()).sent_bytes, 0);
            assert_eq!(t.kind, kind);
            assert_eq!(fs::read(t.path).unwrap(), bytes);
            assert_eq!(
                remote_status(format!("127.0.0.1:{port}"), secret)
                    .unwrap()
                    .state,
                "received"
            );
            relay.stop();
        }
    }
}
