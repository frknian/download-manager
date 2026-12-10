# youtubedl-android, yt-dlp çıktısını Jackson ile yansıma (reflection) üzerinden okur;
# R8 bu sınıfları küçültünce sürüm derlemesi ilk indirmede çöküyordu.
-keep class com.yausername.** { *; }
-keep class com.fasterxml.jackson.** { *; }
-keepattributes *Annotation*,Signature,InnerClasses,EnclosingMethod
-dontwarn com.fasterxml.jackson.**
-dontwarn java.beans.**
# Arşiv açıcı (commons-compress) zip alanlarını yansımayla oluşturur.
-keep class org.apache.commons.compress.** { *; }
-keep class org.apache.commons.io.** { *; }
-dontwarn org.apache.commons.compress.**
