use rodio::{Decoder, OutputStream, Sink};
use std::io::Cursor;
use std::sync::mpsc::{self, Sender};
use std::time::{Duration, Instant};

#[allow(dead_code)]
pub enum AudioCmd {
    PlayBytes(Vec<u8>),
    TogglePause,
    SetVolume(f32),
    Stop,
}

pub struct AudioBackend {
    tx: Sender<AudioCmd>,
}

impl AudioBackend {
    pub fn new() -> Self {
        let (tx, rx) = mpsc::channel::<AudioCmd>();
        std::thread::Builder::new()
            .name("lx-win-audio".into())
            .spawn(move || {
                let Ok((_stream, handle)) = OutputStream::try_default() else {
                    return;
                };
                let mut sink: Option<Sink> = None;
                let mut volume: f32 = 0.85;
                let mut _started_at: Option<Instant> = None;

                while let Ok(cmd) = rx.recv() {
                    match cmd {
                        AudioCmd::PlayBytes(bytes) => {
                            if let Some(old) = sink.take() {
                                old.stop();
                            }
                            if let Ok(new_sink) = Sink::try_new(&handle) {
                                new_sink.set_volume(volume);
                                if let Ok(source) = Decoder::new(Cursor::new(bytes)) {
                                    new_sink.append(source);
                                    new_sink.play();
                                    _started_at = Some(Instant::now());
                                    sink = Some(new_sink);
                                }
                            }
                        }
                        AudioCmd::TogglePause => {
                            if let Some(ref s) = sink {
                                if s.is_paused() {
                                    s.play();
                                } else {
                                    s.pause();
                                }
                            }
                        }
                        AudioCmd::SetVolume(v) => {
                            volume = v.clamp(0.0, 1.0);
                            if let Some(ref s) = sink {
                                s.set_volume(volume);
                            }
                        }
                        AudioCmd::Stop => {
                            if let Some(old) = sink.take() {
                                old.stop();
                            }
                        }
                    }
                    std::thread::sleep(Duration::from_millis(10));
                }
            })
            .expect("spawn audio thread");

        Self { tx }
    }

    pub fn play_bytes(&self, bytes: Vec<u8>) {
        let _ = self.tx.send(AudioCmd::PlayBytes(bytes));
    }

    pub fn toggle_pause(&self) {
        let _ = self.tx.send(AudioCmd::TogglePause);
    }

    pub fn set_volume(&self, v: f32) {
        let _ = self.tx.send(AudioCmd::SetVolume(v));
    }
}
