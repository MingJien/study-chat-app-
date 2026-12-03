/// Public TV1 module entry point. No app/router/theme ownership.
library;

export 'domain/contracts.dart' show AuthContactsApi;
export 'domain/models.dart';
export 'domain/enhancements.dart';
export 'data/http_account_email_gateway.dart';
export 'data/auth_contacts_repository.dart';
export 'data/firebase_gateways.dart';
export 'data/sqlite_contacts_cache.dart';
export 'presentation/auth_screens.dart';
export 'presentation/contacts_screens.dart'
    show ContactsScreen, SearchStudentsScreen;
export 'presentation/profile_screens.dart';
export 'presentation/account_screens.dart';
export 'presentation/qr_screens.dart';
export 'presentation/auth_contacts_placeholder.dart';
