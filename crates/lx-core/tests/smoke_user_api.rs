use lx_core::LxMusicEngine;

#[tokio::test]
#[ignore]
async fn smoke_test_live_user_api() {
    let home = std::env::var("HOME").unwrap();
    let data_dir = format!("{home}/Library/Application Support/LXMusicMe");
    let engine = LxMusicEngine::new(&data_dir).expect("open engine");

    let active = engine
        .init_active_user_api()
        .await
        .expect("init active user api");
    println!("Active user API: {:?}", active.as_ref().map(|a| (&a.name, &a.capabilities)));

    let res = engine
        .search("wy", "周杰伦 晴天", 1, 5)
        .await
        .expect("search wy");
    println!("Found {} tracks on wy", res.tracks.len());
    let track = res.tracks.first().expect("at least 1 track");
    println!("Testing track: {} - {} ({})", track.name, track.singer, track.id);

    match engine.resolve_audio_url(track, None).await {
        Ok(resolved) => {
            println!(
                "SUCCESS! source={:?} quality={:?} url={}",
                resolved.source, resolved.quality, resolved.url
            );
        }
        Err(e) => {
            panic!("FAILED to resolve audio URL: {e}");
        }
    }
}
