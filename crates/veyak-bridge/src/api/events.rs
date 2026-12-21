//! Core event bus exposed to Dart as a stream.

use crate::frb_generated::StreamSink;

/// One event from the core (`ws://message`, `graphql://event`, `grpc://*`,
/// `deep-link://theme-install`…), the payload kept as raw JSON so Dart sees
/// byte-identical data to what the React UI received.
#[derive(Clone, Debug)]
pub struct CoreEventDto {
    pub name: String,
    pub payload_json: String,
}

/// Subscribe to the core event bus. Calling twice starts a second listener;
/// the Dart side should keep a single global stream for app lifetime.
pub async fn subscribe_events(sink: StreamSink<CoreEventDto>) {
    let mut rx = crate::core().subscribe();
    loop {
        match rx.recv().await {
            Ok(ev) => {
                if sink
                    .add(CoreEventDto {
                        name: ev.name,
                        payload_json: ev.payload.to_string(),
                    })
                    .is_err()
                {
                    break;
                }
            }
            Err(tokio::sync::broadcast::error::RecvError::Lagged(n)) => {
                log::warn!("flutter event listener lagged by {n} events");
            }
            Err(tokio::sync::broadcast::error::RecvError::Closed) => break,
        }
    }
}
