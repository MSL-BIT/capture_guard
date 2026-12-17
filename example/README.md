# capture_guard_example

Turn on "Protect this app" and take a screenshot. On iOS, use a real device: the
Simulator's own screenshot button copies the display and bypasses the protection.

`flutter run --dart-define=PROTECT=true` starts with the protection on.

The Android project uses AGP 8.11.1, Gradle 8.14 and Kotlin 2.2.20 to test the
plugin with AGP 8. Build it with Flutter 3.44 and Java 17: newer Flutter versions
may require AGP 9.
