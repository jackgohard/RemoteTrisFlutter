import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Rappresenta un giocatore connesso al server.
/// - socket: canale TCP connesso
/// - name: nome scelto dal client (JOIN)
/// - symbol: "X" o "O" assegnato dal server
class PlayerConn {
  final Socket socket;
  String name;
  String symbol; // "X" or "O"

  PlayerConn(this.socket, {this.name = "", this.symbol = ""});

  /// Invia un messaggio al client.
  /// Usiamo JSON + "\n" per avere un protocollo "line-based"
  /// così lato client possiamo separare i messaggi con LineSplitter().
  void send(Map<String, dynamic> msg) {
    socket.write("${jsonEncode(msg)}\n");
  }
}

/// Una singola "stanza" con massimo 2 giocatori.
class GameRoom {
  PlayerConn? pX;
  PlayerConn? pO;

  /// Griglia 3x3: ogni cella contiene "", "X" oppure "O"
  List<List<String>> board = List.generate(3, (_) => List.filled(3, ""));
  String turn = "X"; // turno attuale: "X" o "O"
  String winner = ""; // "" se nessuno, altrimenti "X" o "O"
  bool draw = false;

  /// La partita può iniziare solo quando ci sono 2 giocatori.
  bool get isFull => pX != null && pO != null;

  /// Invia lo stesso messaggio a entrambi i client (se connessi).
  void broadcast(Map<String, dynamic> msg) {
    pX?.send(msg);
    pO?.send(msg);
  }

  /// Messaggio "STATE": contiene tutto ciò che serve al client per aggiornare la UI.
  /// - Il client NON calcola il risultato: riceve lo stato "ufficiale" dal server.
  Map<String, dynamic> stateMsg() => {
    "type": "STATE",
    "board": board,
    "turn": turn,
    "winner": winner,
    "draw": draw,
  };

  /// Reset della partita:
  /// - pulisce la griglia e rimette il turno a X
  /// - comunica agli utenti il nuovo stato
  void reset() {
    board = List.generate(3, (_) => List.filled(3, ""));
    turn = "X";
    winner = "";
    draw = false;

    broadcast({"type": "INFO", "message": "Game reset"});
    broadcast(stateMsg());
  }

  /// Controllo vittoria per un simbolo ("X" o "O").
  /// Verifica: righe, colonne, diagonali.
  bool _checkWin(String s) {
    for (int r = 0; r < 3; r++) {
      if (board[r][0] == s && board[r][1] == s && board[r][2] == s) return true;
    }
    for (int c = 0; c < 3; c++) {
      if (board[0][c] == s && board[1][c] == s && board[2][c] == s) return true;
    }
    if (board[0][0] == s && board[1][1] == s && board[2][2] == s) return true;
    if (board[0][2] == s && board[1][1] == s && board[2][0] == s) return true;
    return false;
  }

  /// Ritorna true se tutte le celle sono occupate.
  bool _boardFull() {
    for (final row in board) {
      for (final cell in row) {
        if (cell.isEmpty) return false;
      }
    }
    return true;
  }

  /// Metodo centrale della logica:
  /// - valida che la partita sia pronta
  /// - valida turno e mossa
  /// - aggiorna griglia, controlla vittoria/pareggio
  /// - invia STATE a entrambi i client
  ///
  /// Il server impedisce mosse fuori turno o invalidhe.
  void tryMove(PlayerConn p, int row, int col) {
    if (!isFull) {
      p.send({"type": "ERROR", "message": "Waiting for opponent"});
      return;
    }

    if (winner.isNotEmpty || draw) {
      p.send({"type": "ERROR", "message": "Game is over"});
      return;
    }

    // Controllo turno (anti-cheat / anti errori UI client)
    if (p.symbol != turn) {
      p.send({"type": "ERROR", "message": "Not your turn"});
      return;
    }

    // Coordinate valide?
    if (row < 0 || row > 2 || col < 0 || col > 2) {
      p.send({"type": "ERROR", "message": "Out of range"});
      return;
    }

    // Cella libera?
    if (board[row][col].isNotEmpty) {
      p.send({"type": "ERROR", "message": "Cell already taken"});
      return;
    }

    // Applico la mossa
    board[row][col] = p.symbol;

    // Dopo ogni mossa controllo vincita/pareggio
    if (_checkWin(p.symbol)) {
      winner = p.symbol;
      broadcast({"type": "INFO", "message": "Winner: $winner"});
    } else if (_boardFull()) {
      draw = true;
      broadcast({"type": "INFO", "message": "Draw"});
    } else {
      // Se la partita continua, cambio turno
      turn = (turn == "X") ? "O" : "X";
    }

    // In ogni caso invio lo stato aggiornato ad entrambi
    broadcast(stateMsg());
  }
}

Future<void> main() async {
  // anyIPv4 => server ascolta su tutte le interfacce di rete della macchina
  // così puoi connetterti sia da emulatore che da telefono (in LAN).
  final host = InternetAddress.anyIPv4;
  final port = 4040;

  final server = await ServerSocket.bind(host, port);
  print("TCP server listening on $host:$port");

  // Usiamo una sola stanza per semplicità (compito scolastico).
  final room = GameRoom();

  // Il server ascolta nuove connessioni TCP
  server.listen((socket) {
    print(
      "Client connected: ${socket.remoteAddress.address}:${socket.remotePort}",
    );

    // Creo l'oggetto player che rappresenta questo client.
    final player = PlayerConn(socket);

    // Assegno il giocatore a X o O se c'è posto.
    // Se la stanza è piena, rifiuto la connessione (Room full).
    if (room.pX == null && room.pO == null) {
      // Primo giocatore: assegna X o O randomicamente
      final symbols = ["X", "O"];
      symbols.shuffle();
      player.symbol = symbols[0];
      if (player.symbol == "X") {
        room.pX = player;
      } else {
        room.pO = player;
      }
      print(
        "Assigned ${player.symbol} to ${socket.remoteAddress.address}:${socket.remotePort}",
      );
      player.send({"type": "WELCOME", "player": player.symbol});
      player.send({"type": "INFO", "message": "Waiting for opponent..."});
    } else if ((room.pX == null || room.pO == null)) {
      // Secondo giocatore: assegna il simbolo rimanente
      player.symbol = room.pX == null ? "X" : "O";
      if (player.symbol == "X") {
        room.pX = player;
      } else {
        room.pO = player;
      }
      print(
        "Assigned ${player.symbol} to ${socket.remoteAddress.address}:${socket.remotePort}",
      );
      player.send({"type": "WELCOME", "player": player.symbol});
      room.broadcast({
        "type": "INFO",
        "message": "Both players connected. Game start!",
      });
      room.broadcast(room.stateMsg());
    } else {
      print(
        "Room full, rejecting ${socket.remoteAddress.address}:${socket.remotePort}",
      );
      socket.write(
        "${jsonEncode({"type": "ERROR", "message": "Room full"})}\n",
      );
      socket.destroy();
      return;
    }

    // Ricezione messaggi:
    // Socket => Stream<Uint8List> ma utf8.decoder vuole Stream<List<int>>
    // cast<List<int>>() risolve l'invarianza dei generics.
    socket
        .cast<List<int>>()
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(
          (line) {
            try {
              // Parsing JSON: ogni riga è un messaggio
              final msg = jsonDecode(line) as Map<String, dynamic>;
              final type = msg["type"];

              // JOIN: salva nome del giocatore (solo a scopo UI/INFO)
              if (type == "JOIN") {
                player.name = (msg["name"] ?? "").toString();
                player.send({
                  "type": "INFO",
                  "message": "Joined as ${player.name} (${player.symbol})",
                });

                // MOVE: richiesta di mossa (row, col)
              } else if (type == "MOVE") {
                final row = msg["row"];
                final col = msg["col"];

                // Validazione dei tipi prima di chiamare tryMove
                if (row is int && col is int) {
                  room.tryMove(player, row, col);
                } else {
                  player.send({
                    "type": "ERROR",
                    "message": "Invalid MOVE payload",
                  });
                }

                // RESET: reset partita
              } else if (type == "RESET") {
                room.reset();

                // Tipo sconosciuto
              } else {
                player.send({"type": "ERROR", "message": "Unknown type"});
              }
            } catch (e) {
              // JSON malformato o errore parsing: rispondo con errore
              player.send({"type": "ERROR", "message": "Bad JSON"});
            }
          },
          onDone: () {
            // onDone => il socket è stato chiuso (client disconnesso)
            print(
              "Client disconnected: ${socket.remoteAddress.address}:${socket.remotePort}",
            );

            // Libero il posto nella stanza
            if (room.pX?.socket == socket) room.pX = null;
            if (room.pO?.socket == socket) room.pO = null;

            // Reset automatico (per evitare stato incoerente con un player solo)
            room.board = List.generate(3, (_) => List.filled(3, ""));
            room.turn = "X";
            room.winner = "";
            room.draw = false;

            // Avviso l’eventuale giocatore rimasto
            room.broadcast({
              "type": "INFO",
              "message": "Opponent disconnected",
            });
            room.broadcast(room.stateMsg());
          },
          onError: (error) {
            // onError => errore di rete / socket
            print("Socket error: $error");

            if (room.pX?.socket == socket) room.pX = null;
            if (room.pO?.socket == socket) room.pO = null;

            room.board = List.generate(3, (_) => List.filled(3, ""));
            room.turn = "X";
            room.winner = "";
            room.draw = false;

            room.broadcast({
              "type": "INFO",
              "message": "Connection error. Game reset.",
            });
            room.broadcast(room.stateMsg());

            try {
              socket.destroy();
            } catch (_) {}
          },
        );
  });
}
