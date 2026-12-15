package com.wdrvm.factory2027pro;

import android.app.Activity;
import android.Manifest;
import android.content.pm.PackageManager;
import android.os.Bundle;
import android.os.Build;
import android.os.Environment;
import android.provider.MediaStore;
import android.content.ContentValues;
import android.content.Intent;
import android.net.Uri;
import android.webkit.JavascriptInterface;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.webkit.WebResourceResponse;
import androidx.webkit.WebViewAssetLoader;
import android.webkit.WebResourceRequest;
import android.webkit.WebSettings;
import android.webkit.WebChromeClient;
import android.webkit.PermissionRequest;
import android.view.View;
import android.view.WindowManager;
import android.widget.Toast;
import java.io.OutputStream;
import java.io.File;
import java.io.FileOutputStream;
import android.util.Base64;

public class MainActivity extends Activity {
    private static final String APP_HOST = "appassets.androidplatform.net";
    private static final String APP_PATH = "/assets/";
    private WebViewAssetLoader assetLoader;
    private static final String AUTH_HOST = "wttcukddngyxccldksrx.supabase.co";
    private WebView webView;
    private boolean bridgeAttached = false;
    private static final int REQUEST_MICROPHONE = 4102;
    private PermissionRequest pendingMicRequest;

    private boolean isAppOrigin(Uri uri) {
        return uri != null && "https".equalsIgnoreCase(uri.getScheme())
            && APP_HOST.equalsIgnoreCase(uri.getHost());
    }

    private boolean isAppPage(Uri uri) {
        return isAppOrigin(uri) && uri.getPath() != null && uri.getPath().startsWith(APP_PATH);
    }

    private boolean isAuthPage(Uri uri) {
        return uri != null && "https".equalsIgnoreCase(uri.getScheme())
            && AUTH_HOST.equalsIgnoreCase(uri.getHost());
    }

    private void setBridgeForPage(Uri uri) {
        if (webView == null) return;
        if (isAppPage(uri) && !bridgeAttached) {
            webView.addJavascriptInterface(new WdrvmBridge(), "WDRVMNative");
            bridgeAttached = true;
        } else if (!isAppPage(uri) && bridgeAttached) {
            webView.removeJavascriptInterface("WDRVMNative");
            bridgeAttached = false;
        }
    }

    private class WdrvmBridge {
        @JavascriptInterface
        public void saveFile(String base64, String name, String mimeType) {
            try {
                Uri current = Uri.parse(webView.getUrl() == null ? "" : webView.getUrl());
                if (!isAppPage(current)) throw new Exception("مصدر الطلب غير موثوق");
                if (base64 == null || base64.length() > 35000000) throw new Exception("حجم الملف غير مسموح");
                String safeName = name == null ? "WDRVM-export.bin" : name.replaceAll("[^A-Za-z0-9._-]", "_");
                if (safeName.trim().isEmpty()) safeName = "WDRVM-export.bin";
                if (safeName.length() > 120) safeName = safeName.substring(0, 120);
                String safeMime = (mimeType != null && mimeType.matches("[A-Za-z0-9!#$&^_.+-]+/[A-Za-z0-9!#$&^_.+-]+(?:;[A-Za-z0-9=._+-]+)?"))
                    ? mimeType : "application/octet-stream";
                byte[] data = Base64.decode(base64, Base64.DEFAULT);
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    ContentValues values = new ContentValues();
                    values.put(MediaStore.Downloads.DISPLAY_NAME, safeName);
                    values.put(MediaStore.Downloads.MIME_TYPE, safeMime);
                    values.put(MediaStore.Downloads.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS + "/WDRVM");
                    Uri uri = getContentResolver().insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values);
                    if (uri == null) throw new Exception("تعذر إنشاء ملف التنزيل");
                    try (OutputStream out = getContentResolver().openOutputStream(uri)) {
                        if (out == null) throw new Exception("تعذر فتح ملف التنزيل");
                        out.write(data);
                    }
                } else {
                    File dir = new File(getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS), "WDRVM");
                    if (!dir.exists() && !dir.mkdirs()) throw new Exception("تعذر إنشاء مجلد التنزيل");
                    try (FileOutputStream out = new FileOutputStream(new File(dir, safeName))) {
                        out.write(data);
                    }
                }
                runOnUiThread(() -> Toast.makeText(MainActivity.this, "تم حفظ الملف في مجلد التنزيلات / WDRVM", Toast.LENGTH_LONG).show());
            } catch (Exception e) {
                final String message = e.getMessage() == null ? "خطأ غير معروف" : e.getMessage();
                runOnUiThread(() -> Toast.makeText(MainActivity.this, "فشل التصدير: " + message, Toast.LENGTH_LONG).show());
            }
        }
    }

    @Override public void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        getWindow().setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE);
        webView = new WebView(this);
        assetLoader = new WebViewAssetLoader.Builder().addPathHandler("/assets/", new WebViewAssetLoader.AssetsPathHandler(this)).build();
        WebSettings s = webView.getSettings();
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true);
        s.setDatabaseEnabled(true);
        s.setAllowFileAccess(false);
        s.setAllowContentAccess(false);
        webView.setWebViewClient(new WebViewClient() {
            @Override
            public WebResourceResponse shouldInterceptRequest(WebView view, WebResourceRequest request) {
                return assetLoader.shouldInterceptRequest(request.getUrl());
            }
            @Override
            public boolean shouldOverrideUrlLoading(WebView view, WebResourceRequest request) {
                Uri uri = request.getUrl();
                if (isAppPage(uri) || isAuthPage(uri)) return false;
                try {
                    startActivity(new Intent(Intent.ACTION_VIEW, uri));
                } catch (Exception ignored) {
                    Toast.makeText(MainActivity.this, "تعذر فتح الرابط الخارجي", Toast.LENGTH_SHORT).show();
                }
                return true;
            }

            @Override
            public boolean shouldOverrideUrlLoading(WebView view, String url) {
                Uri uri = Uri.parse(url);
                if (isAppPage(uri) || isAuthPage(uri)) return false;
                try {
                    startActivity(new Intent(Intent.ACTION_VIEW, uri));
                } catch (Exception ignored) {
                    Toast.makeText(MainActivity.this, "تعذر فتح الرابط الخارجي", Toast.LENGTH_SHORT).show();
                }
                return true;
            }

            @Override
            public void onPageStarted(WebView view, String url, android.graphics.Bitmap favicon) {
                setBridgeForPage(Uri.parse(url));
                super.onPageStarted(view, url, favicon);
            }

            @Override
            public void onPageFinished(WebView view, String url) {
                setBridgeForPage(Uri.parse(url));
                super.onPageFinished(view, url);
            }
        });
        webView.setWebChromeClient(new WebChromeClient() {
            @Override
            public void onPermissionRequest(PermissionRequest request) {
                runOnUiThread(() -> {
                    Uri origin = request.getOrigin();
                    boolean trustedOrigin = origin != null
                        && "https".equalsIgnoreCase(origin.getScheme())
                        && APP_HOST.equalsIgnoreCase(origin.getHost());
                    boolean audioOnly = request.getResources() != null
                        && request.getResources().length == 1
                        && PermissionRequest.RESOURCE_AUDIO_CAPTURE.equals(request.getResources()[0]);
                    if (!trustedOrigin || !audioOnly) {
                        request.deny();
                        return;
                    }
                    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M
                        || checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED) {
                        request.grant(new String[]{PermissionRequest.RESOURCE_AUDIO_CAPTURE});
                    } else {
                        if (pendingMicRequest != null) pendingMicRequest.deny();
                        pendingMicRequest = request;
                        requestPermissions(new String[]{Manifest.permission.RECORD_AUDIO}, REQUEST_MICROPHONE);
                    }
                });
            }
        });
        webView.setOverScrollMode(View.OVER_SCROLL_NEVER);
        setContentView(webView);
        webView.loadUrl("https://appassets.androidplatform.net/assets/index.html");
    }

    @Override
    public void onRequestPermissionsResult(int requestCode, String[] permissions, int[] grantResults) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults);
        if (requestCode == REQUEST_MICROPHONE && pendingMicRequest != null) {
            PermissionRequest request = pendingMicRequest;
            pendingMicRequest = null;
            boolean granted = grantResults.length > 0 && grantResults[0] == PackageManager.PERMISSION_GRANTED;
            if (granted && isAppOrigin(request.getOrigin())) {
                request.grant(new String[]{PermissionRequest.RESOURCE_AUDIO_CAPTURE});
            } else {
                request.deny();
                Toast.makeText(this, "لم يتم منح إذن الميكروفون للمساعد الصوتي", Toast.LENGTH_LONG).show();
            }
        }
    }

    @Override public void onBackPressed() {
        if (webView != null && webView.canGoBack()) webView.goBack(); else super.onBackPressed();
    }

    @Override protected void onDestroy() {
        if (pendingMicRequest != null) { pendingMicRequest.deny(); pendingMicRequest = null; }
        if (webView != null) webView.destroy();
        super.onDestroy();
    }
}