import 'create_local_events_migration.dart';
import 'create_local_srs_cards_migration.dart';
import 'create_local_user_migration.dart';
import 'create_local_writing_attempts_migration.dart';
import 'create_sync_outbox_migration.dart';
import 'database_migration.dart';

/// Danh sách migration cốt lõi của cơ sở dữ liệu cục bộ ChaiLish.
final List<DatabaseMigration> coreMigrations = [
  CreateSyncOutboxMigration(),
  CreateLocalEventsMigration(),
  CreateLocalUserMigration(),
  CreateLocalSrsCardsMigration(),
  CreateLocalWritingAttemptsMigration(),
];
