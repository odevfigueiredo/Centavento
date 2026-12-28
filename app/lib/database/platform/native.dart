// native.dart
import 'package:budget/database/tables.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:drift/drift.dart';
import 'dart:io';

Future<Directory> lumeDataDirectory() async {
  final base = await getApplicationSupportDirectory();
  final directory = Directory(p.join(base.path, 'lume'));
  await directory.create(recursive: true);
  return directory;
}

Future<FinanceDatabase> constructDb(String dbName,
    {Uint8List? initialDataWeb}) async {
  // the LazyDatabase util lets us find the right location for the file async.
  final db = LazyDatabase(() async {
    // put the database file, called db.sqlite here, into the documents folder
    // for your app.
    final dbFolder = await lumeDataDirectory();
    final file = File(p.join(dbFolder.path, dbName + '.sqlite'));
    // return NativeDatabase(file);
    QueryExecutor foregroundExecutor = NativeDatabase(file);
    QueryExecutor backgroundExecutor = NativeDatabase.createInBackground(file);
    return MultiExecutor(read: foregroundExecutor, write: backgroundExecutor);
  });
  return FinanceDatabase(db);
}

Future<DBFileInfo> getCurrentDBFileInfo() async {
  Uint8List dbFileBytes;
  late Stream<List<int>> mediaStream;

  final dbFolder = await lumeDataDirectory();
  // VACUUM INTO creates a transactionally consistent snapshot, including
  // writes that would otherwise remain in a journal or WAL file.
  final snapshot = File(p.join(
      dbFolder.path, 'backup-${DateTime.now().microsecondsSinceEpoch}.sqlite'));
  try {
    await database.customStatement('VACUUM INTO ?', [snapshot.path]);
    dbFileBytes = await snapshot.readAsBytes();
  } finally {
    if (await snapshot.exists()) await snapshot.delete();
  }
  mediaStream = Stream.value(List<int>.from(dbFileBytes));

  return DBFileInfo(dbFileBytes, mediaStream);
}

Future overwriteDefaultDB(Uint8List dataStore) async {
  final dbFolder = await lumeDataDirectory();
  final dbFile = File(p.join(dbFolder.path, 'db.sqlite'));
  await dbFile.writeAsBytes(dataStore);
  // we need to be able to sync with others after the restore
  await sharedPreferences.setString("dateOfLastSyncedWithClient", "{}");
}
