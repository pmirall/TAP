#!/usr/bin/env bash
set -euo pipefail
SDK="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}"
: "${SDK:?Android SDK missing}"
BT="$SDK/build-tools/35.0.0"
JAR="$SDK/platforms/android-35/android.jar"
mkdir -p build/src/com/tap/magic build/res/xml build/res/values build/classes build/dex
cat > build/AndroidManifest.xml <<'EOF'
<manifest xmlns:android="http://schemas.android.com/apk/res/android" package="com.tap.magic" android:versionCode="1" android:versionName="0.1">
 <uses-sdk android:minSdkVersion="21" android:targetSdkVersion="35"/>
 <uses-permission android:name="android.permission.NFC"/>
 <uses-feature android:name="android.hardware.nfc.hce" android:required="true"/>
 <application android:label="TAP Magic Link" android:theme="@android:style/Theme.Material.NoActionBar" android:allowBackup="false">
  <activity android:name=".MainActivity" android:exported="true">
   <intent-filter><action android:name="android.intent.action.MAIN"/><category android:name="android.intent.category.LAUNCHER"/></intent-filter>
   <intent-filter><action android:name="android.intent.action.SEND"/><category android:name="android.intent.category.DEFAULT"/><data android:mimeType="text/plain"/></intent-filter>
  </activity>
  <service android:name=".TagService" android:exported="true" android:permission="android.permission.BIND_NFC_SERVICE">
   <intent-filter><action android:name="android.nfc.cardemulation.action.HOST_APDU_SERVICE"/></intent-filter>
   <meta-data android:name="android.nfc.cardemulation.host_apdu_service" android:resource="@xml/apduservice"/>
  </service>
 </application>
</manifest>
EOF
cat > build/res/xml/apduservice.xml <<'EOF'
<host-apdu-service xmlns:android="http://schemas.android.com/apk/res/android" android:description="@string/service_name" android:requireDeviceUnlock="true">
 <aid-group android:category="other" android:description="@string/service_name"><aid-filter android:name="D2760000850101"/></aid-group>
</host-apdu-service>
EOF
cat > build/res/values/strings.xml <<'EOF'
<resources><string name="service_name">TAP Magic Link</string></resources>
EOF
cat > build/src/com/tap/magic/MainActivity.java <<'EOF'
package com.tap.magic;
import android.app.Activity;
import android.os.*;
import android.content.*;
import android.nfc.*;
import android.nfc.cardemulation.CardEmulation;
import android.view.*;
import android.widget.*;
import android.graphics.Color;
import android.text.InputType;
import android.net.Uri;
public class MainActivity extends Activity {
 static volatile byte[] active;
 static volatile String event="Sin lecturas";
 static volatile int reads;
 NfcAdapter adapter; boolean armed=false, preferred=false;
 EditText url; TextView status; Button arm;
 Handler handler=new Handler(Looper.getMainLooper());
 final Runnable refresh=new Runnable(){ public void run(){ if(armed) status.setText("LISTO PARA TAP\n"+event+"\nLecturas NDEF completas: "+reads); handler.postDelayed(this,300); }};
 TextView text(String s,int size){TextView t=new TextView(this);t.setText(s);t.setTextSize(size);t.setTextColor(Color.WHITE);return t;}
 @Override public void onCreate(Bundle b){super.onCreate(b);getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON); adapter=NfcAdapter.getDefaultAdapter(this);
 ScrollView scroll=new ScrollView(this); LinearLayout l=new LinearLayout(this);l.setOrientation(1);int p=(int)(24*getResources().getDisplayMetrics().density);l.setPadding(p,p*2,p,p);l.setBackgroundColor(0xff141321);scroll.addView(l);setContentView(scroll);
 l.addView(text("TAP.",42));l.addView(text("MAGIC LINK / laboratorio 01",16));l.addView(text("\nAcerca la parte superior de los móviles. El receptor no necesita instalar nada.\n",18));
 url=new EditText(this);url.setTextColor(Color.WHITE);url.setSingleLine(true);url.setInputType(InputType.TYPE_CLASS_TEXT|InputType.TYPE_TEXT_VARIATION_URI);url.setText("https://example.com/");String shared=getIntent().getStringExtra(Intent.EXTRA_TEXT);if(shared!=null)url.setText(shared.trim());l.addView(url);
 arm=new Button(this);arm.setText("Activar TAP");l.addView(arm);status=text("Activa NFC y prepara el receptor desbloqueado.",16);l.addView(status);
 l.addView(text("\nMantén ambas pantallas encendidas. Junta las partes traseras superiores durante 1–3 segundos; desplaza ligeramente si no hay lectura.\nEn iPhone pulsa el aviso NFC.\nEsta prueba solo transmite un enlace, no archivos.",16));
 arm.setOnClickListener(v->{if(armed){stop();return;} if(adapter==null||!getPackageManager().hasSystemFeature("android.hardware.nfc.hce")){status.setText("Este emisor no admite NFC HCE.");return;}if(!adapter.isEnabled()){status.setText("Activa NFC en Ajustes.");return;}String u=url.getText().toString().trim();Uri parsed=Uri.parse(u);if(!("https".equalsIgnoreCase(parsed.getScheme())||"http".equalsIgnoreCase(parsed.getScheme()))||parsed.getHost()==null){status.setText("Escribe una URL HTTP o HTTPS válida.");return;}byte[] msg=new NdefMessage(new NdefRecord[]{NdefRecord.createUri(u)}).toByteArray();if(msg.length>1022){status.setText("URL demasiado larga.");return;}byte[] f=new byte[msg.length+2];f[0]=(byte)(msg.length>>8);f[1]=(byte)msg.length;System.arraycopy(msg,0,f,2,msg.length);active=f;reads=0;event="Esperando receptor…";armed=true;url.setEnabled(false);arm.setText("Desactivar TAP");try{preferred=CardEmulation.getInstance(adapter).setPreferredService(this,new ComponentName(this,TagService.class));}catch(Exception ignored){} if(Build.VERSION.SDK_INT>=35){try{adapter.setDiscoveryTechnology(this,NfcAdapter.FLAG_READER_DISABLE,NfcAdapter.FLAG_LISTEN_KEEP);}catch(Exception e){event="Modo solo escucha no disponible: "+e.getClass().getSimpleName();}}});
 handler.post(refresh);
 }
 void stop(){active=null;armed=false;if(adapter!=null){if(Build.VERSION.SDK_INT>=35){try{adapter.resetDiscoveryTechnology(this);}catch(Exception ignored){}}if(preferred){try{CardEmulation.getInstance(adapter).unsetPreferredService(this);}catch(Exception ignored){}}}preferred=false;url.setEnabled(true);arm.setText("Activar TAP");status.setText("TAP desactivado. Última lectura: "+event);}
 @Override protected void onPause(){if(armed)stop();super.onPause();}
 @Override protected void onDestroy(){handler.removeCallbacks(refresh);super.onDestroy();}
}
EOF
cat > build/src/com/tap/magic/TagService.java <<'EOF'
package com.tap.magic;
import android.nfc.cardemulation.HostApduService;
import android.os.Bundle;
import java.util.Arrays;
public class TagService extends HostApduService {
 static final byte[] AID={(byte)0xD2,0x76,0,0,(byte)0x85,1,1};
 static final byte[] CC={0,15,0x20,0, (byte)0xF0,0, (byte)0xF0,4,6,(byte)0xE1,4,4,0,0,(byte)0xFF};
 static byte[] sw(int n){return new byte[]{(byte)(n>>8),(byte)n};}
 static byte[] ok(byte[] b,int off,int len){byte[] r=Arrays.copyOfRange(b,off,off+len+2);r[len]=(byte)0x90;r[len+1]=0;return r;}
 int selected=0;boolean app=false, counted=false;byte[] file;boolean[] seen;
 @Override public byte[] processCommandApdu(byte[] a,Bundle extras){
 if(MainActivity.active==null)return sw(0x6985);if(a==null||a.length<4)return sw(0x6700);
 if(a[0]!=0)return sw(0x6E00);int ins=a[1]&255,p1=a[2]&255,p2=a[3]&255;
 if(ins==0xA4){if(a.length<5)return sw(0x6700);int lc=a[4]&255;if(a.length<5+lc)return sw(0x6700);byte[] data=Arrays.copyOfRange(a,5,5+lc);
 if(p1==4&&Arrays.equals(data,AID)){app=true;selected=0;counted=false;file=MainActivity.active.clone();seen=new boolean[file.length];MainActivity.event="AID NFC detectado";return sw(0x9000);}
 if(!app)return sw(0x6999);if(p1==0&&lc==2){int id=((data[0]&255)<<8)|(data[1]&255);if(id==0xE103||id==0xE104){selected=id;return sw(0x9000);}}
 return sw(0x6A82);}
 if(ins==0xB0){if(a.length!=5)return sw(0x6700);if(!app||selected==0)return sw(0x6986);byte[] src=selected==0xE103?CC:file;int off=(p1<<8)|p2,len=a[4]&255;if(len==0)len=256;if(off>=src.length)return sw(0x6B00);int actual=Math.min(len,src.length-off);if(selected==0xE104){for(int i=off;i<off+actual;i++)seen[i]=true;boolean all=true;for(boolean x:seen)all&=x;if(all&&!counted){counted=true;MainActivity.reads++;MainActivity.event="URL leída por NFC (navegador no confirmado)";}}byte[] out=ok(src,off,actual);if(actual<len){out[actual]=0x62;out[actual+1]=(byte)0x82;}return out;}
 return sw(0x6D00);
 }
 @Override public void onDeactivated(int reason){selected=0;app=false;file=null;seen=null;}
}
EOF
"$BT/aapt2" compile --dir build/res -o build/res.zip
"$BT/aapt2" link -I "$JAR" --manifest build/AndroidManifest.xml -o build/unsigned.apk build/res.zip
javac -source 8 -target 8 -bootclasspath "$JAR" -d build/classes $(find build/src -name '*.java')
"$BT/d8" --min-api 21 --lib "$JAR" --output build/dex $(find build/classes -name '*.class')
(cd build/dex && zip -q ../unsigned.apk classes.dex)
"$BT/zipalign" -f 4 build/unsigned.apk build/aligned.apk
keytool -genkeypair -keystore build/debug.jks -storepass android -keypass android -alias androiddebugkey -dname "CN=TAP test" -keyalg RSA -keysize 2048 -validity 3650 -noprompt
"$BT/apksigner" sign --ks build/debug.jks --ks-pass pass:android --key-pass pass:android --out build/TAP-Magic-Link.apk build/aligned.apk
"$BT/apksigner" verify --verbose build/TAP-Magic-Link.apk
