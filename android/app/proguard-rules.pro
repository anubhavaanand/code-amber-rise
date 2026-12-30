# Keep annotations and generic signatures used by Kotlin and Flutter plugins.
-keepattributes *Annotation*, InnerClasses, Signature, Exceptions

# Isar's Android plugin is registered by GeneratedPluginRegistrant.
-keep class dev.isar.isar_flutter_libs.** { *; }

# Keep Kotlin coroutines / metadata attributes used by plugins.
-keep class kotlin.Metadata { *; }
