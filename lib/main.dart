/// SCOPO: Punto di ingresso (entry point) dell'applicazione ShockRecord.
/// COSA FA: Inizializza i servizi core (AppConfig, BleService), blocca l'orientamento dello schermo,
///          configura il tema globale dell'app e gestisce lo SplashScreen iniziale.
/// COLLEGATO A: main_page.dart (per la navigazione post-splash), AppConfig e BleService per la logica di sistema.
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart'; // Necessario per controllare le funzionalità del sistema (es. orientamento)
import 'package:google_fonts/google_fonts.dart'; // Per usare font personalizzati di Google
import 'package:permission_handler/permission_handler.dart'; // Per gestire i permessi (Bluetooth, GPS, etc.)
import 'package:provider/provider.dart';
import 'package:shockrecord/services/ble_service.dart';
import 'package:shockrecord/main_page.dart';
import 'package:shockrecord/services/app_config.dart'; // Importa il servizio delle impostazioni

// Il "main" è il punto di ingresso di ogni app Dart/Flutter.
void main() async {
  // 1. Assicura che tutti i "binding" di Flutter siano inizializzati.
  // È obbligatorio quando si usa "await" prima di "runApp".
  WidgetsFlutterBinding.ensureInitialized();

  // 2. Inizializza il nostro servizio delle impostazioni.
  // Questo caricherà tutti i valori salvati (max travel, zoom, etc.) dal disco.
  await AppConfig.instance.init();

  // 3. Blocca l'orientamento dello schermo solo in verticale.
  // Questo impedisce all'app di ruotare se l'utente gira il telefono.
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
  ]);

  // 4. Avvia l'applicazione Flutter passando il widget radice.
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: BleService.instance),
      ],
      child: const ShockRecordApp(),
    ),
  );
}

/// Il widget radice dell'intera applicazione.
/// Qui definiamo il "DNA" grafico dell'app (Colori, Font, Temi).
class ShockRecordApp extends StatelessWidget {
  const ShockRecordApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ShockRecord',

      // Tema generale dell'app. Tutti i widget useranno questi stili di default.
      theme: ThemeData(
        scaffoldBackgroundColor: Colors.grey[200], // Sfondo grigio chiaro per tutte le pagine
        primaryColor: Colors.orange, // Arancione come colore principale (pulsanti, icone attive, etc.)
        useMaterial3: true, // Abilita le funzionalità grafiche più moderne di Google

        // Definisce lo stile del testo usando "JetBrains Mono" per un look tecnico e "da dati".
        textTheme: GoogleFonts.jetBrainsMonoTextTheme(
          Theme.of(context).textTheme,
        ).copyWith(
          bodyMedium: const TextStyle(color: Colors.black87), // Colore del testo normale
          titleLarge: const TextStyle(color: Colors.orange, fontWeight: FontWeight.bold), // Stile per i titoli grandi
        ),

        // Personalizza l'aspetto di tutte le barre superiori (AppBar) dell'app.
        appBarTheme: AppBarTheme(
          backgroundColor: Colors.black, // Sfondo nero
          centerTitle: true,
          titleTextStyle: GoogleFonts.jetBrainsMono(
            color: Colors.orange, // Scritte arancioni
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
          iconTheme: const IconThemeData(
            color: Colors.white, // Icone (es. freccia back) bianche
          ),
        ),

        // Personalizza la barra di navigazione inferiore.
        bottomNavigationBarTheme: const BottomNavigationBarThemeData(
          backgroundColor: Colors.black,
          selectedItemColor: Colors.orange, // Icona attiva in arancione
          unselectedItemColor: Colors.white70, // Icone inattive in bianco semi-trasparente
        ),
      ),

      // La prima schermata che viene caricata all'avvio dell'app.
      home: const SplashScreen(),

      // Rimuove la fastidiosa etichetta "Debug" in alto a destra.
      debugShowCheckedModeBanner: false,
    );
  }
}

/// Schermata iniziale di caricamento (SplashScreen).
/// Il suo scopo è chiedere i permessi e mostrare il logo mentre l'app si prepara.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();

    // Appena la schermata viene creata, eseguiamo due operazioni in sequenza:
    _requestPermissions().then((_) {
      // 1. Dopo aver ottenuto (o chiesto) i permessi...
      // 2. Avviamo un timer di 2 secondi.
      Timer(
        const Duration(seconds: 2),
        // 3. Alla fine del timer, navighiamo alla pagina principale.
            () => Navigator.pushReplacement(
          context,
          // Usiamo pushReplacement per sostituire lo splash screen, impedendo
          // all'utente di tornarci indietro con il tasto "back" del telefono.
          MaterialPageRoute(builder: (context) => const MainPage()),
        ),
      );
    });
  }

  /// Funzione asincrona per richiedere i permessi necessari al Bluetooth.
  Future<void> _requestPermissions() async {
    // Per Android, la scansione e connessione Bluetooth richiedono anche il permesso di localizzazione.
    await [
      Permission.bluetoothScan, // Permesso per trovare dispositivi BT
      Permission.bluetoothConnect, // Permesso per connettersi ai dispositivi trovati
      Permission.location, // Permesso di posizione, obbligatorio per la scansione BT
    ].request();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Spacer(flex: 2), // Spazio flessibile per spingere il contenuto verso il centro

            // Titolo dell'app
            Text(
              'SHOCK RECORD',
              style: GoogleFonts.jetBrainsMono(
                fontSize: 32,
                fontWeight: FontWeight.bold,
                color: Colors.orange,
              ),
            ),

            const Spacer(flex: 1),

            // Il nostro logo, caricato dalla cartella 'assets'
            Image.asset('assets/logo.jpg', width: 200),
            const SizedBox(height: 20),

            // Cerchio di caricamento animato (Spinner)
            const CircularProgressIndicator(
              valueColor: AlwaysStoppedAnimation(Colors.orange),
            ),
            const Spacer(flex: 3),

            // Copyright notice in fondo alla pagina
            const Text(
              'Umberto Barone © 2026',
              style: TextStyle(fontSize: 12, color: Colors.black54),
            ),
            const SizedBox(height: 20), // Un po' di spazio dal bordo inferiore
          ],
        ),
      ),
    );
  }
}