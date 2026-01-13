# Tris Online TCP
**Autore:** Jacopo Rigo

---

## Descrizione del progetto
**Tris Online TCP** è un’applicazione mobile sviluppata in **Flutter** che permette a **due utenti di giocare a distanza** al gioco del Tris (Tic-Tac-Toe).

Il progetto utilizza un’architettura **client–server** composta da:
- un **server TCP** scritto in Dart che gestisce la logica del gioco e i turni
- un **client grafico mobile Flutter** che consente agli utenti di interagire con la partita

La comunicazione avviene tramite **socket TCP persistenti** e messaggi strutturati in formato **JSON**.

---

## Funzionalità principali
- Connessione di due giocatori a un server TCP
- Assegnazione automatica dei simboli (**X** e **O**)
- Gestione corretta dei turni di gioco
- Validazione delle mosse lato server
- Sincronizzazione in tempo reale dello stato della partita
- Rilevamento della vittoria o del pareggio
- Reset della partita
- Gestione della disconnessione di un giocatore

---

## Controlli dell’app
- **Tap su una cella della griglia:** invia la mossa al server (solo se è il proprio turno)
- **Pulsante Reset:** richiede il reset della partita
- **Messaggi di stato:** indicano turno, vittoria, pareggio o errori

---

## Scelte di sviluppo e motivazioni

### Architettura client–server
Il server TCP è progettato come **autorità della partita**:
- mantiene lo stato della griglia di gioco
- controlla la validità delle mosse
- gestisce i turni
- invia lo stato aggiornato a entrambi i client

Questa scelta garantisce una partita corretta e sincronizzata, evitando comportamenti non validi da parte dei client.

---

### Comunicazione tramite socket TCP
L’utilizzo del protocollo **TCP** consente:
- una connessione persistente
- una comunicazione bidirezionale in tempo reale
- una gestione affidabile dei messaggi

I messaggi sono codificati in **JSON** e separati tramite caratteri di nuova linea (`\n`) per facilitarne la lettura.

---

### Gestione dello stato nel client Flutter
Nel client Flutter:
- viene utilizzato un **StatefulWidget** per aggiornare l’interfaccia
- lo stato della partita è rappresentato da una classe `GameState`
- l’interfaccia viene aggiornata in base ai messaggi `STATE` ricevuti dal server

---

### Struttura del codice
- **server.dart**  
  Gestisce le connessioni TCP, la logica del gioco, i turni e la validazione delle mosse.
- **game_client.dart**  
  Gestisce la comunicazione con il server e il parsing dei messaggi JSON.
- **main.dart**  
  Gestisce l’interfaccia grafica e l’interazione dell’utente.

La suddivisione in moduli rende il codice più chiaro e manutenibile.

---

## Note tecniche

### Gestione degli stream TCP
I socket TCP producono stream di byte che vengono:
- convertiti in testo tramite `utf8.decoder`
- suddivisi in singoli messaggi tramite `LineSplitter`

Questo approccio permette una comunicazione stabile e continua tra client e server.
