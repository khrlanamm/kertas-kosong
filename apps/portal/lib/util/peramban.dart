import 'peramban_stub.dart' if (dart.library.js_interop) 'peramban_web.dart';

/// Browser bawaan aplikasi seperti Instagram dan TikTok. Google menolak login dari browser ini.
bool adalahBrowserDalamAplikasi(String agen) =>
    RegExp(r'FBAN|FBAV|FB_IAB|Instagram|Line/|MicroMessenger|TikTok|musical_ly|BytedanceWebview|Snapchat|; wv\)').hasMatch(agen);

bool get diBrowserDalamAplikasi => adalahBrowserDalamAplikasi(agenPengguna);
