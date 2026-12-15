# ONNX Runtime usa reflexión/JNI: si R8 renombra estas clases, la app se cae en release.
-keep class ai.onnxruntime.** { *; }

# Vosk llama a su librería nativa con JNA, que también usa reflexión.
-keep class org.vosk.** { *; }
-keep class com.sun.jna.** { *; }
-keepclassmembers class * extends com.sun.jna.** { public *; }
-dontwarn java.awt.**

# El lector de texto solo usa letras latinas; estos idiomas no se incluyen.
-dontwarn com.google.mlkit.vision.text.**
