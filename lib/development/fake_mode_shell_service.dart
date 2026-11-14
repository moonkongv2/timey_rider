import 'package:flutter/foundation.dart';

/// In-memory P1 fixture only. Does not read or write application persistence.
class FakeModeShellService extends ChangeNotifier {
  FakeModeShellService({this.childName = '', this.hasSeenOnboarding = false});

  String childName;
  bool hasSeenOnboarding;

  Future<void> finishOnboarding() async {
    hasSeenOnboarding = true;
    notifyListeners();
  }

  Future<void> saveChildName(String name) async {
    childName = name.trim();
    notifyListeners();
  }
}
