import 'package:flutter/material.dart';
import 'game_client.dart';

void main() => runApp(const MyApp());

/// App Flutter:
/// - ConnectPage: inserisci host/porta/nome e connetti
/// - GamePage: mostra la griglia e gestisce i turni
class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Remote Tris',
      theme: ThemeData(useMaterial3: true),
      home: const ConnectPage(),
    );
  }
}

/// Pagina di connessione:
/// utile per testare con emulatori diversi e IP diversi.
class ConnectPage extends StatefulWidget {
  const ConnectPage({super.key});

  @override
  State<ConnectPage> createState() => _ConnectPageState();
}

class _ConnectPageState extends State<ConnectPage> {
  // Default emulator: host PC = 10.0.2.2
  final hostCtrl = TextEditingController(text: "10.0.2.2");
  final portCtrl = TextEditingController(text: "4040");
  final nameCtrl = TextEditingController(text: "Player");

  bool loading = false;
  String error = "";

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Connessione")),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(
              controller: hostCtrl,
              decoration: const InputDecoration(labelText: "Host/IP"),
            ),
            TextField(
              controller: portCtrl,
              decoration: const InputDecoration(labelText: "Porta"),
              keyboardType: TextInputType.number,
            ),
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: "Nome"),
            ),
            const SizedBox(height: 16),

            // Mostro eventuale errore di connessione
            if (error.isNotEmpty)
              Text(error, style: const TextStyle(color: Colors.red)),

            const Spacer(),

            /// Bottone connessione:
            /// - crea GameClient
            /// - si connette
            /// - passa alla pagina di gioco
            FilledButton(
              onPressed: loading
                  ? null
                  : () async {
                      setState(() {
                        loading = true;
                        error = "";
                      });

                      try {
                        final client = GameClient();

                        await client.connect(
                          hostCtrl.text.trim(),
                          int.parse(portCtrl.text.trim()),
                          name: nameCtrl.text.trim(),
                        );

                        if (!mounted) return;

                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => GamePage(
                              client: client,
                              playerName: nameCtrl.text.trim(),
                            ),
                          ),
                        );
                      } catch (e) {
                        setState(() {
                          error = "Connessione fallita: $e";
                        });
                      } finally {
                        if (mounted) {
                          setState(() => loading = false);
                        }
                      }
                    },
              child: Text(loading ? "Connessione..." : "Connetti"),
            )
          ],
        ),
      ),
    );
  }
}

/// Pagina di gioco:
/// - ascolta i messaggi dal server
/// - aggiorna lo stato (GameState)
/// - abilita il tap solo se è il tuo turno e la cella è vuota
class GamePage extends StatefulWidget {
  final GameClient client;
  final String playerName;

  const GamePage({
    super.key,
    required this.client,
    required this.playerName,
  });

  @override
  State<GamePage> createState() => _GamePageState();
}

class _GamePageState extends State<GamePage> {
  String mySymbol = ""; // lo assegna il server con WELCOME
  String info = ""; // messaggi INFO/ERROR
  GameState state = GameState.empty(); // stato mostrato in UI

  @override
  void initState() {
    super.initState();

    // Listener dei messaggi ricevuti dal server
    widget.client.messages.listen((msg) {
      final type = msg["type"];

      setState(() {
        if (type == "WELCOME") {
          // Il server assegna X o O
          mySymbol = msg["player"].toString();
        } else if (type == "INFO") {
          // Messaggi informativi (waiting, winner, ecc.)
          info = msg["message"].toString();
        } else if (type == "STATE") {
          // Aggiorna la griglia/turno/vittoria/pareggio
          state = GameState.fromJson(msg);
        } else if (type == "ERROR") {
          // Errori dal server: mossa non valida o fuori turno
          info = "Errore: ${msg["message"]}";
        }
      });
    });
  }

  /// Il client può inviare una mossa SOLO se:
  /// - ha ricevuto il simbolo
  /// - è il suo turno
  /// - la partita non è finita
  bool get myTurn =>
      mySymbol.isNotEmpty &&
      state.turn == mySymbol &&
      state.winner.isEmpty &&
      !state.draw;

  @override
  Widget build(BuildContext context) {
    // Stato testuale utile per capire chi gioca e se la partita è finita
    final status = state.winner.isNotEmpty
        ? "Vince: ${state.winner}"
        : state.draw
            ? "Pareggio"
            : mySymbol.isEmpty
                ? "Assegnazione simbolo..."
                : myTurn
                    ? "Tocca a te ($mySymbol)"
                    : "Tocca all'altro (${state.turn})";

    return Scaffold(
      appBar: AppBar(
        title: const Text("Tris Online"),
        actions: [
          // Reset = invio richiesta al server
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => widget.client.reset(),
            tooltip: "Reset",
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Text(
              "Giocatore: ${widget.playerName}  |  Simbolo: ${mySymbol.isEmpty ? "?" : mySymbol}",
            ),
            const SizedBox(height: 8),
            Text(
              status,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),

            if (info.isNotEmpty) Text(info),

            const SizedBox(height: 16),

            // Griglia 3x3
            Expanded(
              child: Center(
                child: AspectRatio(
                  aspectRatio: 1,
                  child: GridView.builder(
                    itemCount: 9,
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                    ),
                    itemBuilder: (_, i) {
                      final r = i ~/ 3;
                      final c = i % 3;
                      final v = state.board[r][c];

                      return InkWell(
                        // Il tap invia la mossa SOLO se è il mio turno e la cella è vuota
                        onTap: myTurn && v.isEmpty
                            ? () => widget.client.move(r, c)
                            : null,
                        child: Card(
                          child: Center(
                            child: Text(
                              v.isEmpty ? "" : v,
                              style: const TextStyle(fontSize: 48),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}