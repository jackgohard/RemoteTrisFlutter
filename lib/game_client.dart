import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Classe che rappresenta lo stato della partita che il client mostra.
/// Lo stato arriva dal server (STATE)
/// Il client lo usa solo per la UI (non decide vincitori/turni).
class GameState {
  final List<List<String>> board;
  final String turn;
  final String winner;
  final bool draw;

  GameState({
    required this.board,
    required this.turn,
    required this.winner,
    required this.draw,
  });

  /// Stato iniziale "vuoto"
  factory GameState.empty() => GameState(
    board: List.generate(3, (_) => List.filled(3, "")),
    turn: "X",
    winner: "",
    draw: false,
  );

  /// Costruisce GameState da JSON (messaggio STATE del server)
  factory GameState.fromJson(Map<String, dynamic> json) {
    final b = (json["board"] as List)
        .map((row) => (row as List).map((c) => c.toString()).toList())
        .toList();

    return GameState(
      board: b,
      turn: json["turn"].toString(),
      winner: json["winner"].toString(),
      draw: json["draw"] == true,
    );
  }
}

/// Gestisce la comunicazione TCP:
/// - connect(): connessione al server
/// - messages: stream di messaggi (Map JSON)
/// - move/reset: invio richieste
class GameClient {
  Socket? _socket;
  final List<Map<String, dynamic>> _pendingMessages = [];

  /// StreamController broadcast:
  /// broadcast = più listener possono ascoltare i messaggi (utile in UI)
  final _incoming = StreamController<Map<String, dynamic>>.broadcast();
  bool _hasListener = false;

  GameClient() {
    _incoming.onListen = () {
      if (!_hasListener) {
        _hasListener = true;
        // Invia i messaggi in sospeso in modo asincrono
        Future.microtask(() {
          for (final msg in _pendingMessages) {
            _incoming.add(msg);
          }
          _pendingMessages.clear();
        });
      }
    };
  }

  Stream<Map<String, dynamic>> get messages => _incoming.stream;

  /// Connessione al server TCP.
  /// Importante:
  /// - su Android Emulator host del PC è 10.0.2.2
  Future<void> connect(String host, int port, {required String name}) async {
    _socket = await Socket.connect(host, port);

    // Lettura dei dati dal socket:
    // cast<List<int>>() serve perché Socket emette Uint8List.
    _socket!
        .cast<List<int>>()
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(
          (line) {
            try {
              final msg = jsonDecode(line) as Map<String, dynamic>;
              if (_hasListener) {
                _incoming.add(msg);
              } else {
                _pendingMessages.add(msg);
              }
            } catch (_) {
              // se arriva qualcosa di non-JSON, ignoriamo (opzionale)
            }
          },
          onDone: () {
            // Se il server chiude la connessione
            _incoming.add({
              "type": "INFO",
              "message": "Disconnected from server",
            });
          },
          onError: (e) {
            _incoming.add({"type": "ERROR", "message": "Socket error: $e"});
          },
        );

    // Appena connessi inviamo JOIN con il nome
    send({"type": "JOIN", "name": name});
  }

  /// Invia un messaggio JSON al server (sempre terminato da \n)
  void send(Map<String, dynamic> msg) {
    _socket?.write("${jsonEncode(msg)}\n");
  }

  /// Richiesta mossa
  void move(int row, int col) => send({"type": "MOVE", "row": row, "col": col});

  /// Richiesta reset partita
  void reset() => send({"type": "RESET"});

  /// Chiude correttamente la connessione e lo stream
  Future<void> disconnect() async {
    await _socket?.close();
    await _incoming.close();
  }
}
