import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

bool isConnectedFromResults(List<ConnectivityResult> results) {
  return results.any((result) => result != ConnectivityResult.none);
}

final connectivityStreamProvider = StreamProvider<bool>((ref) async* {
  final connectivity = Connectivity();
  final initial = await connectivity.checkConnectivity();
  yield isConnectedFromResults(initial);

  await for (final results in connectivity.onConnectivityChanged) {
    yield isConnectedFromResults(results);
  }
});
