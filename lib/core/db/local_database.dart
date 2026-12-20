import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../contracts/service_contracts.dart';
import '../models/models.dart';

/// SQLite-backed local storage for Android DNS query events.
///
/// Supports injecting a custom [databasePath] (such as [inMemoryDatabasePath])
/// and [databaseFactory] (such as `databaseFactoryFfi` in unit tests).
class SqfliteLocalDatabase implements LocalDatabaseService {
  SqfliteLocalDatabase({
    String? databasePath,
    DatabaseFactory? databaseFactory,
    this.maxRows = defaultMaxRows,
  })  : _customPath = databasePath,
        _customFactory = databaseFactory;

  static const String defaultDbFileName = 'know_my_price.db';
  static const String dnsEventsTable = 'dns_events';
  static const int defaultMaxRows = 10000;
  static const int _schemaVersion = 1;

  final String? _customPath;
  final DatabaseFactory? _customFactory;
  final int maxRows;

  Database? _db;

  Future<Database> _ensureOpen() async {
    if (_db == null || !_db!.isOpen) {
      await init();
    }
    return _db!;
  }

  @override
  Future<void> init() async {
    if (_db != null && _db!.isOpen) return;

    final factory = _customFactory ?? databaseFactory;
    final String path;
    if (_customPath != null && _customPath.isNotEmpty) {
      path = _customPath;
    } else {
      final dbDir = await factory.getDatabasesPath();
      path = p.join(dbDir, defaultDbFileName);
    }

    _db = await factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: _schemaVersion,
        onCreate: _onCreate,
      ),
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE $dnsEventsTable (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        domain TEXT NOT NULL,
        query_type TEXT NOT NULL,
        timestamp_ms INTEGER NOT NULL,
        foreground_app_hint TEXT
      )
    ''');
    await db.execute('''
      CREATE INDEX idx_dns_events_timestamp_ms
      ON $dnsEventsTable (timestamp_ms DESC)
    ''');
  }

  Map<String, Object?> _eventToRow(DnsQueryEvent event) {
    return {
      'domain': event.domain.trim().toLowerCase(),
      'query_type': event.queryType,
      'timestamp_ms': event.timestampMs,
      'foreground_app_hint': event.foregroundAppHint,
    };
  }

  DnsQueryEvent _rowToEvent(Map<String, Object?> row) {
    return DnsQueryEvent(
      id: (row['id'] as num?)?.toInt(),
      domain: (row['domain'] as String?) ?? '',
      queryType: (row['query_type'] as String?) ?? 'A',
      timestampMs: (row['timestamp_ms'] as num?)?.toInt() ?? 0,
      foregroundAppHint: row['foreground_app_hint'] as String?,
    );
  }

  @override
  Future<void> insertDnsEvent(DnsQueryEvent event) async {
    final db = await _ensureOpen();
    await db.transaction((txn) async {
      await txn.insert(dnsEventsTable, _eventToRow(event));
      await _pruneIfExceeded(txn);
    });
  }

  @override
  Future<void> insertDnsEvents(List<DnsQueryEvent> events) async {
    if (events.isEmpty) return;
    final db = await _ensureOpen();
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final event in events) {
        batch.insert(dnsEventsTable, _eventToRow(event));
      }
      await batch.commit(noResult: true);
      await _pruneIfExceeded(txn);
    });
  }

  Future<void> _pruneIfExceeded(DatabaseExecutor executor) async {
    if (maxRows <= 0) return;
    final countRows = await executor.rawQuery(
      'SELECT COUNT(*) AS cnt FROM $dnsEventsTable',
    );
    final total = Sqflite.firstIntValue(countRows) ?? 0;
    if (total <= maxRows) return;

    final excess = total - maxRows;
    await executor.rawDelete(
      '''
      DELETE FROM $dnsEventsTable
      WHERE id IN (
        SELECT id FROM $dnsEventsTable
        ORDER BY timestamp_ms ASC, id ASC
        LIMIT ?
      )
      ''',
      [excess],
    );
  }

  @override
  Future<List<DnsQueryEvent>> getRecentDnsEvents({int limit = 500}) async {
    final db = await _ensureOpen();
    final safeLimit = limit <= 0 ? 0 : limit;
    if (safeLimit == 0) return const [];

    final rows = await db.query(
      dnsEventsTable,
      columns: const [
        'id',
        'domain',
        'query_type',
        'timestamp_ms',
        'foreground_app_hint',
      ],
      orderBy: 'timestamp_ms DESC, id DESC',
      limit: safeLimit,
    );
    return rows.map(_rowToEvent).toList();
  }

  @override
  Future<int> getDnsEventCount() async {
    final db = await _ensureOpen();
    final result = await db.rawQuery(
      'SELECT COUNT(*) AS cnt FROM $dnsEventsTable',
    );
    return Sqflite.firstIntValue(result) ?? 0;
  }

  @override
  Future<void> clearDnsEvents() async {
    final db = await _ensureOpen();
    await db.delete(dnsEventsTable);
  }

  @override
  Future<void> close() async {
    final db = _db;
    _db = null;
    if (db != null && db.isOpen) {
      await db.close();
    }
  }
}
