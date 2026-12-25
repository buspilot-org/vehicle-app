/// Vehicle event channel to the Buspilot engine (internal concept,
/// `server.md` › "Vehicle events"). Positions go to the engine's
/// `/v1/positions` through the Traccar Client SDK, which cannot carry extra
/// data; everything else the phone knows (tags, device health) goes here.
///
/// - [VehicleEvent]: the events and their JSON format.
/// - [JsonlQueue]: the offline queue on the phone.
/// - [EventUploader]: batch upload with retry and backoff.
/// - [ShiftEventSender]: sends a shift phone's health with the driver's sign-in.
/// - [tagEventFor], [tagsOnBoardEvent], [HealthEventScheduler]: event sources.
library;

export 'event_sources.dart';
export 'event_uploader.dart';
export 'jsonl_queue.dart';
export 'shift_event_sender.dart';
export 'vehicle_event.dart';
