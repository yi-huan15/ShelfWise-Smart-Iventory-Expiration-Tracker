import 'package:flutter/foundation.dart';

/// Which tab is open. Lets the sidebar (drawer) change tabs.
class NavState extends ChangeNotifier {
  int index = 0;
  void go(int i) {
    if (i == index) return;
    index = i;
    notifyListeners();
  }
}
