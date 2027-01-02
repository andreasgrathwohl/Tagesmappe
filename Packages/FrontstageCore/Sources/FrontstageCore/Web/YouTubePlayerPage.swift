import Foundation

/// Die Seite, die den eingebetteten YouTube-Player trägt (FR-26). Die App lädt sie mit `origin` als Basisadresse.
public enum YouTubePlayerPage {
  /// YouTube verlangt für Apps die Kennung der App als `Referer` und `origin`: `https://<Bundle-ID>`, klein geschrieben.
  public static func origin(bundleID: String) -> URL? {
    let host = bundleID.lowercased()
    guard isHostName(host) else { return nil }
    return URL(string: "https://" + host)
  }

  /// Seite mit Player; `nil`, wenn Kennung oder Ursprung nicht gefahrlos in das Skript passen.
  public static func html(videoID: String, origin: URL) -> String? {
    guard WebAddress.isYouTubeVideoID(videoID), origin.scheme == "https", let host = origin.host, isHostName(host)
    else { return nil }
    // Nur Schema und Rechner: YouTube vergleicht den Ursprung ohne Schrägstrich am Ende.
    let originText = "https://" + host
    // Keine Regler und kein `autoplay`: Gesteuert wird nur über die Tasten der App. Die Erlaubnis zum Abspielen
    // (`allow="autoplay"`) und die Referrer-Regel setzt die IFrame-API selbst an ihrem `iframe`.
    return """
      <!DOCTYPE html>
      <html>
      <head>
      <meta charset="utf-8">
      <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1">
      <meta name="referrer" content="strict-origin-when-cross-origin">
      <style>
      html, body { margin: 0; padding: 0; width: 100%; height: 100%; overflow: hidden; background: #000; }
      #player { display: block; width: 100%; height: 100%; border: 0; }
      </style>
      </head>
      <body>
      <div id="player"></div>
      <script>
      (function () {
        var player = null, ready = false, clock = null;
        function post(message) {
          window.webkit.messageHandlers.frontstage.postMessage(JSON.stringify(message));
        }
        function stopClock() {
          if (clock !== null) { clearInterval(clock); clock = null; }
        }
        function startClock() {
          stopClock();
          clock = setInterval(function () { post({ event: 'time', value: player.getCurrentTime() }); }, 100);
        }
        // Vor `onReady` hat der Player noch keine Methoden: Befehle verfallen dann still.
        window.frontstage = {
          play: function () { if (ready) { player.playVideo(); } },
          pause: function () { if (ready) { player.pauseVideo(); } },
          seek: function (seconds) { if (ready) { player.seekTo(seconds, true); } },
          mute: function () { if (ready) { player.mute(); } },
          unmute: function () { if (ready) { player.unMute(); } }
        };
        window.onYouTubeIframeAPIReady = function () {
          player = new YT.Player('player', {
            host: 'https://www.youtube-nocookie.com',
            videoId: '\(videoID)',
            width: '100%',
            height: '100%',
            playerVars: {
              controls: 0, disablekb: 1, fs: 0, playsinline: 1, rel: 0, iv_load_policy: 3, hl: 'de',
              origin: '\(originText)'
            },
            events: {
              onReady: function () { ready = true; post({ event: 'ready' }); },
              onStateChange: function (change) {
                // Die Zeit kommt nur, solange das Video läuft.
                if (change.data === YT.PlayerState.PLAYING) { startClock(); } else { stopClock(); }
                post({ event: 'state', value: change.data });
              },
              onError: function (failure) { stopClock(); post({ event: 'error', value: failure.data }); }
            }
          });
        };
      })();
      </script>
      <script src="https://www.youtube.com/iframe_api"></script>
      </body>
      </html>
      """
  }

  /// YouTube verlangt mindestens 200 × 200 Punkt.
  public static func isLargeEnough(width: Double, height: Double) -> Bool { width >= 200 && height >= 200 }

  private static func isHostName(_ text: String) -> Bool {
    !text.isEmpty && text.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "." || $0 == "-") }
  }
}

/// Befehl der App an die Seite.
public enum YouTubeCommand: Equatable, Sendable {
  case play
  case pause
  case seek(Double)
  case mute
  case unmute

  /// JavaScript für `evaluateJavaScript`.
  public var script: String {
    switch self {
    case .play: "frontstage.play()"
    case .pause: "frontstage.pause()"
    // „nan“ oder „inf“ wären in JavaScript unbekannte Namen.
    case .seek(let seconds): "frontstage.seek(\(seconds.isFinite ? seconds : 0))"
    case .mute: "frontstage.mute()"
    case .unmute: "frontstage.unmute()"
    }
  }
}

/// Zustand des Players, mit den Zahlen der IFrame-API.
public enum YouTubeState: Int, Sendable {
  case unstarted = -1
  case ended
  case playing
  case paused
  case buffering
  case cued = 5
}

/// Meldung der Seite an die App.
public enum YouTubeEvent: Equatable, Sendable {
  case ready
  case state(YouTubeState)
  case time(Double)
  /// Fehlernummer der IFrame-API.
  case failed(Int)

  private struct Message: Decodable {
    var event: String
    var value: Double?
  }

  /// `nil` bei allem, was die Seite nicht so schickt.
  public init?(json: String) {
    guard let message = try? JSONDecoder().decode(Message.self, from: Data(json.utf8)) else { return nil }
    switch (message.event, message.value) {
    case ("ready", _):
      self = .ready
    case ("state", let value?):
      guard let number = Int(exactly: value), let state = YouTubeState(rawValue: number) else { return nil }
      self = .state(state)
    case ("time", let value?):
      self = .time(value)
    case ("error", let value?):
      guard let number = Int(exactly: value) else { return nil }
      self = .failed(number)
    default:
      return nil
    }
  }
}
