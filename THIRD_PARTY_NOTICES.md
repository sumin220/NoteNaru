# Third-party software

NoteNaru's original source is under the [MIT License](LICENSE). This does not
change the licenses of its dependencies. Generated bindings and third-party
libraries are built locally rather than vendored in this repository.

| Component | License | Purpose |
| --- | --- | --- |
| [UniFFI](https://github.com/mozilla/uniffi-rs) | MPL-2.0 | Rust / Swift / Kotlin bindings |
| [SPAKE2](https://github.com/RustCrypto/PAKEs/tree/master/spake2) | MIT OR Apache-2.0 | Code-authenticated pairing |
| Rust serde / serde_json / rand / hex / base64 / thiserror | MIT OR Apache-2.0 | Serialization, randomness and utilities |
| RustCrypto sha2 / aes-gcm | MIT OR Apache-2.0 | Hashing and authenticated encryption |
| AndroidX / Jetpack Compose | Apache-2.0 | Android UI and platform integration |
| [JNA](https://github.com/java-native-access/jna) | Apache-2.0 OR LGPL-2.1-or-later | Native library access |

`Cargo.lock` and the Gradle files record the selected dependencies. Their source
packages include the full applicable notices. Binary redistribution must retain
the relevant dependency notices; no binary release is published here yet.

README organization was informed by the documentation of
[LocalSend](https://github.com/localsend/localsend) and
[Syncthing](https://github.com/syncthing/syncthing). NoteNaru is an independent
project and does not use their application code or claim protocol compatibility.
