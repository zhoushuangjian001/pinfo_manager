import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

Future<Database> openWorkbenchDatabase(
  File dbFile, {
  String? databaseKey,
}) async {
  await dbFile.parent.create(recursive: true);

  final database = sqlite3.open(dbFile.path);
  final key = databaseKey;
  if (key != null && key.isNotEmpty) {
    database
      ..execute("PRAGMA cipher = 'sqlcipher';")
      ..execute("PRAGMA legacy = 4;")
      ..execute("PRAGMA key = '${_escapePragmaString(key)}';");
  }

  database
    ..execute('PRAGMA foreign_keys = ON;')
    ..execute('PRAGMA journal_mode = DELETE;')
    ..execute('PRAGMA synchronous = FULL;')
    ..execute('PRAGMA busy_timeout = 5000;')
    ..execute('PRAGMA temp_store = MEMORY;')
    ..execute('PRAGMA secure_delete = ON;');

  return database;
}

String _escapePragmaString(String value) {
  return value.replaceAll("'", "''");
}
