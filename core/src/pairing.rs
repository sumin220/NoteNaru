//! An ephemeral human code authenticates a PAKE; it never becomes the file key.
use super::*;
use spake2::{Ed25519Group, Identity, Password, Spake2};
use std::time::Instant;

pub(crate) const MAGIC: [u8; 4] = *b"NNP1";
const ALPHABET: &[u8] = b"ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
const LIFETIME: Duration = Duration::from_secs(300);
const MAX_ATTEMPTS: u8 = 5;
const CLIENT: &[u8] = b"NoteNaru macOS pairing v1";
const TABLET: &[u8] = b"NoteNaru tablet pairing v1";
const PROOF: &[u8] = b"NoteNaru pair client confirmation v1";

pub(crate) struct PairingWindow {
    code: String,
    generation: u64,
    expires: Instant,
    attempts: u8,
}

#[derive(Clone, Default, uniffi::Record)]
pub struct PairingCode {
    pub code: String,
    pub seconds_remaining: u32,
    pub active: bool,
}

#[uniffi::export]
impl Relay {
    pub fn begin_pairing(&self) -> PairingCode {
        let mut random = [0u8; 8];
        rand::thread_rng().fill_bytes(&mut random);
        let code: String = random
            .iter()
            .map(|v| ALPHABET[(v & 31) as usize] as char)
            .collect();
        *self.pairing.lock().unwrap() = Some(PairingWindow {
            code,
            generation: rand::thread_rng().next_u64(),
            expires: Instant::now() + LIFETIME,
            attempts: 0,
        });
        self.pairing_code()
    }

    pub fn pairing_code(&self) -> PairingCode {
        let window = self.pairing.lock().unwrap();
        match window
            .as_ref()
            .filter(|w| w.expires > Instant::now() && w.attempts < MAX_ATTEMPTS)
        {
            Some(w) => PairingCode {
                code: w.code.clone(),
                seconds_remaining: w
                    .expires
                    .saturating_duration_since(Instant::now())
                    .as_secs() as u32,
                active: true,
            },
            None => PairingCode::default(),
        }
    }
}

fn packet(stream: &mut TcpStream, data: &[u8]) -> Result<()> {
    if data.is_empty() || data.len() > 512 {
        return Err(err("잘못된 연결 메시지"));
    }
    stream
        .write_all(&(data.len() as u16).to_be_bytes())
        .map_err(err)?;
    stream.write_all(data).map_err(err)
}
fn receive(stream: &mut TcpStream) -> Result<Vec<u8>> {
    let mut length = [0u8; 2];
    stream.read_exact(&mut length).map_err(err)?;
    let size = u16::from_be_bytes(length) as usize;
    if !(1..=512).contains(&size) {
        return Err(err(
            "연결 코드가 없거나 만료됐습니다. 태블릿에서 새 코드를 만드세요",
        ));
    }
    let mut data = vec![0; size];
    stream.read_exact(&mut data).map_err(err)?;
    Ok(data)
}
fn channel_key(shared: &[u8], direction: &[u8]) -> Vec<u8> {
    let mut hash = Sha256::new();
    hash.update(b"NoteNaru pairing channel v1");
    hash.update(direction);
    hash.update(shared);
    hash.finalize().to_vec()
}

pub(crate) fn serve(relay: &Relay, stream: &mut TcpStream, secret: &[u8]) -> Result<()> {
    let (code, generation) = {
        let mut window = relay.pairing.lock().unwrap();
        let w = window
            .as_mut()
            .filter(|w| w.expires > Instant::now() && w.attempts < MAX_ATTEMPTS)
            .ok_or_else(|| err("연결 코드 만료"))?;
        w.attempts += 1;
        (w.code.clone(), w.generation)
    };
    let inbound = receive(stream)?;
    let (exchange, outbound) = Spake2::<Ed25519Group>::start_b(
        &Password::new(code.as_bytes()),
        &Identity::new(CLIENT),
        &Identity::new(TABLET),
    );
    packet(stream, &outbound)?;
    let shared = exchange
        .finish(&inbound)
        .map_err(|_| err("연결 코드가 다릅니다"))?;
    let confirmation = open(&receive(stream)?, &channel_key(&shared, CLIENT))?;
    if confirmation != PROOF {
        return Err(err("연결 확인 실패"));
    }
    {
        let mut window = relay.pairing.lock().unwrap();
        if !window
            .as_ref()
            .is_some_and(|w| w.generation == generation && w.expires > Instant::now())
        {
            return Err(err("연결 코드가 갱신되거나 만료됐습니다"));
        }
        *window = None; // A successful exchange consumes this code exactly once.
    }
    packet(
        stream,
        &seal(
            hex::encode(secret).as_bytes(),
            &channel_key(&shared, TABLET),
        )?,
    )
}

#[uniffi::export]
pub fn pair_device(address: String, code: String) -> Result<String> {
    let code = code.trim().to_ascii_uppercase();
    if code.len() != 8 || !code.bytes().all(|c| ALPHABET.contains(&c)) {
        return Err(err("태블릿에 표시된 8자리 연결 코드를 입력하세요"));
    }
    let address = address
        .to_socket_addrs()
        .map_err(err)?
        .next()
        .ok_or_else(|| err("태블릿 주소를 확인하세요"))?;
    let mut stream = TcpStream::connect_timeout(&address, Duration::from_secs(8)).map_err(err)?;
    stream
        .set_read_timeout(Some(Duration::from_secs(8)))
        .map_err(err)?;
    stream
        .set_write_timeout(Some(Duration::from_secs(8)))
        .map_err(err)?;
    stream.write_all(&MAGIC).map_err(err)?;
    let (exchange, outbound) = Spake2::<Ed25519Group>::start_a(
        &Password::new(code.as_bytes()),
        &Identity::new(CLIENT),
        &Identity::new(TABLET),
    );
    packet(&mut stream, &outbound)?;
    let shared = exchange
        .finish(&receive(&mut stream)?)
        .map_err(|_| err("연결 코드를 확인하세요"))?;
    packet(&mut stream, &seal(PROOF, &channel_key(&shared, CLIENT))?)?;
    let secret = String::from_utf8(open(&receive(&mut stream)?, &channel_key(&shared, TABLET))?)
        .map_err(err)?;
    key(&secret)?;
    Ok(secret)
}

#[cfg(test)]
mod tests {
    use super::*;
    fn endpoint() -> (tempfile::TempDir, Arc<Relay>, String, String) {
        let d = tempfile::tempdir().unwrap();
        let relay = Relay::new(d.path().to_str().unwrap().into()).unwrap();
        let socket = TcpListener::bind("127.0.0.1:0").unwrap();
        let address = socket.local_addr().unwrap().to_string();
        let secret = new_pairing_key();
        relay
            .clone()
            .start_on(socket, key(&secret).unwrap())
            .unwrap();
        (d, relay, address, secret)
    }
    #[test]
    fn short_code_pairs_once_and_preserves_original_file_transport() {
        let (d, relay, address, secret) = endpoint();
        let code = relay.begin_pairing();
        assert_eq!(code.code.len(), 8);
        assert!(code
            .code
            .bytes()
            .all(|b| b.is_ascii_uppercase() || b.is_ascii_digit()));
        let paired = pair_device(address.clone(), code.code.clone()).unwrap();
        assert_eq!(paired, secret);
        assert!(!relay.pairing_code().active);
        assert!(pair_device(address.clone(), code.code).is_err());
        assert!(remote_status(address.clone(), paired.clone())
            .unwrap()
            .id
            .is_empty());
        let source = d.path().join("original.pdf");
        let pdf = include_bytes!("../../fixtures/notenaru-original.pdf");
        fs::write(&source, pdf).unwrap();
        let t = send_file(
            address,
            paired,
            source.to_str().unwrap().into(),
            "paired-transfer-01".into(),
        )
        .unwrap();
        assert_eq!(fs::read(t.path).unwrap(), pdf);
        relay.stop();
    }
    #[test]
    fn wrong_expired_and_exhausted_codes_do_not_disclose_file_key() {
        let (_d, relay, address, _secret) = endpoint();
        let code = relay.begin_pairing();
        let wrong = if code.code == "AAAAAAAA" {
            "BBBBBBBB"
        } else {
            "AAAAAAAA"
        };
        for _ in 0..MAX_ATTEMPTS {
            assert!(pair_device(address.clone(), wrong.into()).is_err());
        }
        assert!(!relay.pairing_code().active);
        assert!(pair_device(address.clone(), code.code).is_err());
        let expired = relay.begin_pairing();
        relay.pairing.lock().unwrap().as_mut().unwrap().expires = Instant::now();
        assert!(pair_device(address.clone(), expired.code).is_err());
        let previous = relay.begin_pairing();
        relay.begin_pairing();
        assert!(pair_device(address.clone(), previous.code).is_err());
        assert!(pair_device(address, "1234".into()).is_err());
        relay.stop();
    }
}
