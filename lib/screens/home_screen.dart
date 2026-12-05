/**
 * SCOPO: Schermata principale (Home) dell'applicazione.
 * COSA FA: Mostra il menu di navigazione principale, lo stato della connessione Bluetooth 
 *          e avvisa se il setup della bici necessita di sincronizzazione con il dispositivo.
 * COLLEGATO A: MainPage (per la navigazione), BleService (stato connessione), BikeSetup.
 */
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shockrecord/models/bike_setup.dart';
import 'package:shockrecord/services/ble_service.dart';

/// The HomeScreen is the main page of the app.
/// Being a StatelessWidget, it receives data (Bluetooth and Setup) from the parent components (MainPage).
class HomeScreen extends StatelessWidget {
  final bool isConnected; // Indicates if we are connected to the bike
  final Function(int) onNavigate; // Allows navigating to other pages
  final BikeSetup? activeSetup; // Contains the loaded setup (can be null)
  final bool isSetupSynced; // Indicates if the setup was successfully sent to the on-board device

  const HomeScreen({
    super.key,
    required this.isConnected,
    required this.onNavigate,
    this.activeSetup,
    required this.isSetupSynced,
  });

  @override
  Widget build(BuildContext context) {
    final bleService = Provider.of<BleService>(context);
    final bool connected = bleService.isConnected;
    
    // Read the screen width to make icons and margins proportional
    final screenWidth = MediaQuery.of(context).size.width;

    // If the setup is missing or not synchronized with the on-board device, show a warning
    final bool needsSyncWarning = activeSetup == null || !isSetupSynced;

    // --- STATUS MESSAGE LOGIC (Displayed under BIKE SETUP) ---
    Widget statusMessage;
    if (activeSetup == null) {
      statusMessage = const Text(
        'Add your first setup', // Message if the database is empty
        style: TextStyle(color: Colors.blueGrey, fontStyle: FontStyle.italic),
      );
    } else if (!isSetupSynced) {
      statusMessage = const Text(
        'Connect to on-board device to synchronize', // Message if the setup is not yet on the bike
        style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w500),
      );
    } else {
      statusMessage = Text(
        'Current setup: ${activeSetup!.setupName}', // Message if everything is okay
        style: const TextStyle(color: Colors.green, fontWeight: FontWeight.w500),
      );
    }

    return Scaffold(
      body: SafeArea(
        // SafeArea prevents content from going under the status bar or navigation bar
        child: Column(
          children: [
            // --- BLUETOOTH STATUS BAR (Top right) ---
            Padding(
              padding: EdgeInsets.all(screenWidth * 0.04),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Icon(
                    connected ? Icons.bluetooth_connected : Icons.bluetooth_disabled,
                    color: connected ? Colors.green : Colors.red,
                  ),
                ],
              ),
            ),

            // --- MAIN NAVIGATION MENU ---
            Expanded(
              child: ListView(
                padding: EdgeInsets.symmetric(horizontal: screenWidth * 0.02),
                children: [
                  // APP SETTINGS page
                  _buildNavigationItem(context, Icons.settings_outlined, 'APP SETTING', 'Manage app setting', () => onNavigate(1)),

                  // BIKE SETUP page (the one with the most dynamic logic)
                  _buildNavigationItem(
                    context,
                    Icons.tune,
                    'BIKE SETUP',
                    'Keep track of your settings',
                    () => onNavigate(2),
                    secondarySubtitle: statusMessage, // Shows the setup name or error
                    trailingWidget: needsSyncWarning
                        ? _buildWarningAnimation() // Shows the flashing triangle if synchronization is needed
                        : const Icon(Icons.check_circle, color: Colors.green), // Shows the checkmark if okay
                  ),

                  // MANAGER page (On-board device connection and File Manager)
                  _buildNavigationItem(context, Icons.developer_board, 'MANAGER', 'Manage files and device memory', () => onNavigate(3)),

                  // CALIBRATION & SAG page (Real-time data and SAG setup)
                  _buildNavigationItem(context, Icons.speed, 'CALIBRATION & SAG', 'Monitor live travel and set sag', () => onNavigate(4)),

                  // ANALYSIS page (Charts and technical calculations)
                  _buildNavigationItem(context, Icons.analytics_outlined, 'ANALYSIS', 'Analyze your ride', () => onNavigate(5)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Helper Function: avoids repeating the same code for each menu row.
  /// Builds a Card containing the icon, title, and two subtitles.
  Widget _buildNavigationItem(
    BuildContext context,
    IconData icon,
    String title,
    String subtitle,
    VoidCallback onTap,
    {Widget? trailingWidget, Widget? secondarySubtitle}
  ) {
    return Card(
      elevation: 2, // Adds a slight shadow
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: ListTile(
        leading: Icon(icon, color: Colors.orange, size: 32), // Orange icon on the left
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(subtitle), // First row of the subtitle (fixed)
            if (secondarySubtitle != null) Padding(
              padding: const EdgeInsets.only(top: 4.0),
              child: secondarySubtitle, // Second row (dynamic, e.g., setup name)
            ),
          ],
        ),
        trailing: trailingWidget, // Status icon or warning on the right
        onTap: onTap, // Tap action
      ),
    );
  }

  /// Creates the flashing animation for the sync warning.
  /// Uses TweenAnimationBuilder to cyclically change opacity (transparency).
  Widget _buildWarningAnimation() {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.2, end: 1.0), // Opacity going from 20% to 100%
      duration: const Duration(milliseconds: 800), // Flashing speed
      builder: (context, value, child) {
        return Opacity(
          opacity: value, // Applies the animation value
          child: const Icon(
            Icons.warning_amber_rounded,
            color: Colors.orange,
            size: 28,
          ),
        );
      },
      onEnd: () {},
    );
  }
}
