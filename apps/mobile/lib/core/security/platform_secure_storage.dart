import 'package:flutter_secure_storage/flutter_secure_storage.dart';

FlutterSecureStorage get platformSecureStorage =>
    const FlutterSecureStorage(aOptions: AndroidOptions());
