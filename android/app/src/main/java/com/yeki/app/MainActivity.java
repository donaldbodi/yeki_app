package com.yeki.app;

import android.view.WindowManager;

import androidx.annotation.NonNull;

import io.flutter.embedding.android.FlutterFragmentActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodChannel;

// FlutterFragmentActivity : exigé par la connexion par empreinte (local_auth).
public class MainActivity extends FlutterFragmentActivity {
    /** Canal utilisé par `ProtectionEcran` (lib/services/protection_ecran.dart). */
    private static final String CANAL = "yeki/protection_ecran";

    @Override
    public void configureFlutterEngine(@NonNull FlutterEngine flutterEngine) {
        super.configureFlutterEngine(flutterEngine);
        new MethodChannel(flutterEngine.getDartExecutor().getBinaryMessenger(), CANAL)
            .setMethodCallHandler((call, result) -> {
                if ("definir".equals(call.method)) {
                    final Boolean active = call.argument("active");
                    runOnUiThread(() -> {
                        // FLAG_SECURE : captures et enregistrements d'écran
                        // donnent une image noire, aperçu masqué dans les
                        // applications récentes.
                        if (Boolean.TRUE.equals(active)) {
                            getWindow().addFlags(WindowManager.LayoutParams.FLAG_SECURE);
                        } else {
                            getWindow().clearFlags(WindowManager.LayoutParams.FLAG_SECURE);
                        }
                    });
                    result.success(null);
                } else {
                    result.notImplemented();
                }
            });
    }
}
