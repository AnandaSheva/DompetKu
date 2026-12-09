final _values = <String, String>{};
bool _trusted = false;

Future<void> initializeSessionStorage() async {
  _values.clear();
  _trusted = false;
}

Future<void> flushSessionStorage() async {}

bool get trustedDevice => _trusted;
void rememberDevice(bool value) => _trusted = value;
void reloadBrowser() {}
void warnBeforeLeaving(bool value) {}

void setSessionNotice(String value) => _values['notice'] = value;
String? takeSessionNotice() => _values.remove('notice');

String? readPendingWrites(String uid) => _values['pending.$uid'];
void savePendingWrites(String uid, String? value) {
  if (value == null) {
    _values.remove('pending.$uid');
  } else {
    _values['pending.$uid'] = value;
  }
}

bool get isLoginRoute => true;
void openLoginRoute() {}
void openAccountRoute() {}

String? get legacyOwner => _values['legacy-owner'];
void rememberLegacyOwner(String uid) => _values['legacy-owner'] = uid;
