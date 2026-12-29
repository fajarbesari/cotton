// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localization.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String numberargument(int num) {
    return '$num';
  }

  @override
  String stringargument(String string) {
    return '$string';
  }

  @override
  String get welcome => 'Welcome to Cotton';

  @override
  String get spontanious => 'Your notes, encrypted and private.';

  @override
  String get signin => 'Sign in to your vault';

  @override
  String get username => 'Username';

  @override
  String get password => 'Password';

  @override
  String get loginbutton => 'Sign in';

  @override
  String get createaccount => 'Create an account';

  @override
  String get policy => 'Privacy Policy 2026';

  @override
  String get applicationName => 'Cotton';

  @override
  String get applicationVersion => '1.0.0';

  @override
  String get applicationLegalese => '© 2026 Cotton. All rights reserved.';

  @override
  String get errorPasswordValidation =>
      'Password must be at least 8 characters.';

  @override
  String get authenticationsuccessful => 'Signed in successfully.';

  @override
  String get authenticationExceptionMessage =>
      'Sign-in failed. Check your username and password.';

  @override
  String get register => 'Create your account';

  @override
  String get registerheadline => 'Start protecting your notes';

  @override
  String get registertitle => 'Keep private notes only you can unlock.';

  @override
  String get registerbutton => 'Create account';

  @override
  String get emptyUsernameValidation => 'Username can\'t be empty.';

  @override
  String get charUsernameValidation =>
      'Username must be at least 5 characters.';

  @override
  String get emptyPasswordValidation => 'Password can\'t be empty.';

  @override
  String get charPasswordValidation =>
      'Password must be at least 8 characters.';

  @override
  String get registerNow => 'Don\'t have an account? Sign up';

  @override
  String get registersuccessful => 'Account created successfully.';

  @override
  String get registerfailed =>
      'Couldn\'t create your account. Please try again.';

  @override
  String get setuppindecryption => 'Set up your decryption PIN';

  @override
  String get createpinbutton => 'Create PIN';

  @override
  String get pincreatesuccessful => 'PIN created successfully.';

  @override
  String get pincreatedfailed => 'Couldn\'t create PIN. Please sign in again.';

  @override
  String greetingday(DateTime date) {
    final intl.DateFormat dateDateFormat = intl.DateFormat.Hms(localeName);
    final String dateString = dateDateFormat.format(date);

    return 'Good $dateString';
  }

  @override
  String clock(DateTime date) {
    final intl.DateFormat dateDateFormat = intl.DateFormat.Hms(localeName);
    final String dateString = dateDateFormat.format(date);

    return '$dateString';
  }

  @override
  String userloggedin(String username) {
    return '$username';
  }

  @override
  String get dashboard => 'Dashboard';

  @override
  String get totalDashboardTitle => 'Total';

  @override
  String get totalDashboardLabel => 'Encrypted notes created in this account';

  @override
  String get waitingDashboardTitle => 'Scheduled';

  @override
  String get waitingDashboardLabel =>
      'Notes waiting to unlock at the scheduled time';

  @override
  String get deletedDashboardTitle => 'Deleted';

  @override
  String get deletedDashboardLabel => 'Notes you can still restore';

  @override
  String get importanceDashboardTitle => 'Important';

  @override
  String get importanceDashboardLabel => 'Your highest-priority notes';

  @override
  String get createpininformation =>
      'Your PIN is required to decrypt notes and protect access to your vault.';

  @override
  String get erroremptypinvalidation => 'PIN can\'t be empty.';

  @override
  String get errorcharspinvalidation => 'PIN must be at least 7 characters.';

  @override
  String get encryption => 'Encryption';

  @override
  String get createcotton => 'Create';

  @override
  String get decryptionschedulenonactive => 'Decryption schedule';

  @override
  String decryptionscheduleactive(
    DateTime week,
    DateTime day,
    DateTime month,
    DateTime year,
    DateTime hms,
  ) {
    final intl.DateFormat weekDateFormat = intl.DateFormat.EEEE(localeName);
    final String weekString = weekDateFormat.format(week);
    final intl.DateFormat dayDateFormat = intl.DateFormat.d(localeName);
    final String dayString = dayDateFormat.format(day);
    final intl.DateFormat monthDateFormat = intl.DateFormat.MMM(localeName);
    final String monthString = monthDateFormat.format(month);
    final intl.DateFormat yearDateFormat = intl.DateFormat.y(localeName);
    final String yearString = yearDateFormat.format(year);
    final intl.DateFormat hmsDateFormat = intl.DateFormat.Hms(localeName);
    final String hmsString = hmsDateFormat.format(hms);

    return 'Scheduled for $weekString, $dayString $monthString $yearString at $hmsString';
  }

  @override
  String get importancelevel => 'Priority level';

  @override
  String get encrytionbutton => 'Encrypt note';

  @override
  String get encryptionsuccessful => 'Note encrypted successfully.';

  @override
  String get encryptionfailed =>
      'Couldn\'t encrypt note. Please sign in again.';

  @override
  String get encryptioncollectionitemdeleteconfirmationtitle =>
      'Delete this note?';

  @override
  String get encryptioncollectionitemdeletionaccepted => 'Delete';

  @override
  String get emptycollection => 'No encrypted notes yet.';

  @override
  String get encryptioncollectionitemdeletiondeclined => 'Cancel';

  @override
  String get encryptioncollectionitemlatestdecryptiontitle => 'Last decrypted';

  @override
  String encryptioncollectionitemlatestdecryptiondatestamp(
    DateTime week,
    DateTime d,
    DateTime mmm,
    DateTime y,
  ) {
    final intl.DateFormat weekDateFormat = intl.DateFormat.EEEE(localeName);
    final String weekString = weekDateFormat.format(week);
    final intl.DateFormat dDateFormat = intl.DateFormat.d(localeName);
    final String dString = dDateFormat.format(d);
    final intl.DateFormat mmmDateFormat = intl.DateFormat.MMM(localeName);
    final String mmmString = mmmDateFormat.format(mmm);
    final intl.DateFormat yDateFormat = intl.DateFormat.y(localeName);
    final String yString = yDateFormat.format(y);

    return '$weekString, $dString $mmmString $yString';
  }

  @override
  String get recycleitemdeletedtitle => 'Deleted on';

  @override
  String recycledeleteddatestamp(
    DateTime week,
    DateTime d,
    DateTime mmm,
    DateTime y,
  ) {
    final intl.DateFormat weekDateFormat = intl.DateFormat.EEEE(localeName);
    final String weekString = weekDateFormat.format(week);
    final intl.DateFormat dDateFormat = intl.DateFormat.d(localeName);
    final String dString = dDateFormat.format(d);
    final intl.DateFormat mmmDateFormat = intl.DateFormat.MMM(localeName);
    final String mmmString = mmmDateFormat.format(mmm);
    final intl.DateFormat yDateFormat = intl.DateFormat.y(localeName);
    final String yString = yDateFormat.format(y);

    return '$weekString, $dString $mmmString $yString';
  }

  @override
  String get recycledestroytooltip => 'Delete permanently';

  @override
  String get recyclerestoretooltip => 'Restore';

  @override
  String get emptyrecycle => 'Recycle bin is empty.';

  @override
  String get profile => 'Profile';

  @override
  String get yours => 'Your details';

  @override
  String get usernameprofile => 'Username';

  @override
  String get firstnameprofile => 'First name';

  @override
  String get lastnameprofile => 'Last name';

  @override
  String get preferences => 'Preferences';

  @override
  String get algorithmpreferenceslabel => 'Algorithm';

  @override
  String algoritmpreferences(String algorithm) {
    return '$algorithm';
  }

  @override
  String get secretkeypreferenceslabel => 'Secret key';

  @override
  String secretkeypreferences(String secretkey) {
    return '$secretkey';
  }

  @override
  String get thememodepreferenceslabel => 'Theme';

  @override
  String thememodepreferences(String thememode) {
    return '$thememode';
  }

  @override
  String get modifyprofilepopmenu => 'Edit profile';

  @override
  String get changeencryptorpopmenu => 'Change encryption settings';

  @override
  String get aboutpopmenu => 'About';

  @override
  String get logoutpopmenu => 'Sign out';

  @override
  String get modifyprofiletitle => 'Edit profile';

  @override
  String get newusername => 'New username';

  @override
  String get newfirstname => 'New first name';

  @override
  String get newlastname => 'New last name';

  @override
  String get modifyusernameinformation =>
      'Only change your username if you really need to. You\'ll use it to sign in.';

  @override
  String get modifyencryptortitle => 'Encryption settings';

  @override
  String modifyencryptoralgorithmselected(String algorithm) {
    return '$algorithm';
  }

  @override
  String modifyencryptoralgorithmdescriptionselected(String algorithm) {
    return '$algorithm';
  }

  @override
  String get modifysecreykeyinformation =>
      'For stronger security, generate a new secret key.';

  @override
  String get logoutconfirmation => 'Sign out of Cotton?';

  @override
  String get logoutconfirmationaccepted => 'Sign out';

  @override
  String get logoutconfirmationdeclined => 'Cancel';

  @override
  String get nearestdecryption => 'Next unlock';

  @override
  String get nearestdecryptionhoursremaining => 'Time remaining';

  @override
  String nearesthourscountdown(String time) {
    return '$time';
  }

  @override
  String nearestdecryptionsheduleat(
    DateTime week,
    DateTime d,
    DateTime MMM,
    DateTime yyy,
  ) {
    final intl.DateFormat weekDateFormat = intl.DateFormat.EEEE(localeName);
    final String weekString = weekDateFormat.format(week);
    final intl.DateFormat dDateFormat = intl.DateFormat.d(localeName);
    final String dString = dDateFormat.format(d);
    final intl.DateFormat MMMDateFormat = intl.DateFormat.MMM(localeName);
    final String MMMString = MMMDateFormat.format(MMM);
    final intl.DateFormat yyyDateFormat = intl.DateFormat.y(localeName);
    final String yyyString = yyyDateFormat.format(yyy);

    return 'Unlocks on $weekString, $dString $MMMString $yyyString';
  }

  @override
  String get latestdecyption => 'Last decryption';

  @override
  String latestdecryptiondatestamp(
    DateTime week,
    DateTime d,
    DateTime mmm,
    DateTime yyy,
  ) {
    final intl.DateFormat weekDateFormat = intl.DateFormat.EEEE(localeName);
    final String weekString = weekDateFormat.format(week);
    final intl.DateFormat dDateFormat = intl.DateFormat.d(localeName);
    final String dString = dDateFormat.format(d);
    final intl.DateFormat mmmDateFormat = intl.DateFormat.MMM(localeName);
    final String mmmString = mmmDateFormat.format(mmm);
    final intl.DateFormat yyyDateFormat = intl.DateFormat.y(localeName);
    final String yyyString = yyyDateFormat.format(yyy);

    return '$weekString, $dString $mmmString $yyyString';
  }

  @override
  String latestdecryptionhours(DateTime hms) {
    final intl.DateFormat hmsDateFormat = intl.DateFormat.Hms(localeName);
    final String hmsString = hmsDateFormat.format(hms);

    return '$hmsString';
  }

  @override
  String latestdecryptioncodecrypt(String code) {
    return 'Code: $code';
  }

  @override
  String get vaultOverview => 'Vault overview';

  @override
  String get recentActivity => 'Recent activity';

  @override
  String get needsAttention => 'Needs attention';

  @override
  String get greetingMorning => 'Good morning';

  @override
  String get greetingAfternoon => 'Good afternoon';

  @override
  String get greetingEvening => 'Good evening';

  @override
  String get greetingNight => 'Good night';

  @override
  String greetingMorningName(String name) {
    return 'Good morning, $name';
  }

  @override
  String greetingAfternoonName(String name) {
    return 'Good afternoon, $name';
  }

  @override
  String greetingEveningName(String name) {
    return 'Good evening, $name';
  }

  @override
  String greetingNightName(String name) {
    return 'Good night, $name';
  }

  @override
  String get vaultReadySubtitle => 'Your vault is ready.';

  @override
  String get vaultSetupSubtitle => 'Set up your vault PIN to get started.';

  @override
  String get protectVaultTitle => 'Protect your vault';

  @override
  String get protectVaultMessage =>
      'Create a decryption PIN before opening encrypted notes. Your notes stay locked until you do.';

  @override
  String get vaultProtectedTitle => 'Vault protected';

  @override
  String get vaultProtectedMessage =>
      'Your decryption PIN is set. Encrypted notes can only be opened with it.';

  @override
  String get statTotalNotes => 'Total notes';

  @override
  String get statTotalNotesDesc => 'Encrypted notes in your vault';

  @override
  String get statScheduled => 'Scheduled';

  @override
  String get statScheduledDesc => 'Waiting for unlock time';

  @override
  String get statRecycleBin => 'In recycle bin';

  @override
  String get statRecycleBinDesc => 'Deleted notes you can restore';

  @override
  String get statImportant => 'Important';

  @override
  String get statImportantDesc => 'Marked as high priority';

  @override
  String get lastUnlocked => 'Last unlocked';

  @override
  String get unlockedBadge => 'Unlocked';

  @override
  String get noActivityYet => 'No activity yet';

  @override
  String get noActivityYetDesc =>
      'When you decrypt a note, the last unlock will appear here.';

  @override
  String noteIdLabel(String id) {
    return 'Note ID $id';
  }

  @override
  String get vaultEmptyTitle => 'Your vault is empty';

  @override
  String get vaultEmptyMessage =>
      'Create your first encrypted note. It will be protected and only readable with your PIN.';

  @override
  String get dashboardLoadErrorTitle => 'Could not load vault overview';

  @override
  String get retry => 'Retry';

  @override
  String get nextUnlock => 'Next unlock';

  @override
  String get unlocksIn => 'Unlocks in';

  @override
  String unlockWindowOpens(String date, String time) {
    return 'Unlock window opens $date at $time.';
  }

  @override
  String unlockWindowOpened(String date, String time) {
    return 'Unlock window opened $date at $time.';
  }

  @override
  String get fiveMinuteWarning =>
      'You\'ll have 5 minutes to decrypt before the note is permanently erased.';

  @override
  String get decryptBeforeErased => 'Decrypt before it\'s erased';

  @override
  String get autoErasesIn => 'Auto-erases in';

  @override
  String get decryptNow => 'Decrypt now';

  @override
  String get scheduledBadge => 'Scheduled';

  @override
  String get readyNowBadge => 'Ready now';

  @override
  String get readyNowBody =>
      'This note is available to decrypt now. When the timer ends, it will be permanently erased.';

  @override
  String get scheduledReadySnack =>
      'A scheduled note is ready. You have 5 minutes to decrypt it.';

  @override
  String get scheduledErasedSnack =>
      'Scheduled note erased. The unlock window ended.';

  @override
  String get nearestLoadErrorTitle => 'Can\'t load scheduled note';

  @override
  String get nearestLoadErrorMessage => 'Check and try again.';

  @override
  String get navHome => 'Home';

  @override
  String get navVault => 'Vault';

  @override
  String get navProfile => 'Profile';

  @override
  String get loginWelcomeBack => 'Welcome back';

  @override
  String get loginSubtitle =>
      'Sign in with your email to open your encrypted notes.';

  @override
  String get loginPasswordHint => 'Enter your password';

  @override
  String get loginErrorInvalid =>
      'Email or password is incorrect. Check both and try again.';

  @override
  String get loginErrorGeneric => 'Something went wrong. Try again.';

  @override
  String get loginErrorTitle => 'Couldn\'t sign in';

  @override
  String get loginErrorServer =>
      'The server couldn\'t sign you in right now. Try again in a few minutes.';

  @override
  String get loginErrorDisabled =>
      'This account has been disabled. Contact the people who run this service.';

  @override
  String get loginErrorSession =>
      'This device couldn\'t save your session. Allow this app to store data, then try again.';

  @override
  String get loginAccountReadyTitle => 'Your account is ready';

  @override
  String get loginAccountReadyMessage => 'Sign in to open your notes.';

  @override
  String get registerLocalTitle => 'Create your account';

  @override
  String get registerLocalSubtitle =>
      'We\'ll email you a 6-digit code to confirm your address.';

  @override
  String get registerHaveAccount => 'Already have an account? Sign in';

  @override
  String get registerPasswordHint => 'Create a password';

  @override
  String get registerPasswordHelper =>
      'At least 8 characters. Use something you can remember.';

  @override
  String get emailLabel => 'Email';

  @override
  String get emailHint => 'name@example.com';

  @override
  String get emailHelper => 'You\'ll use it to sign in on any device.';

  @override
  String get emailEmptyValidation => 'Email can\'t be empty.';

  @override
  String get emailInvalidValidation =>
      'Enter a valid email address, like name@example.com.';

  @override
  String get registerErrorEmailTaken =>
      'This email is already registered. Sign in instead.';

  @override
  String get registerErrorRejected =>
      'The server didn\'t accept this registration. Try again later.';

  @override
  String get verifyEmailTitle => 'Check your email';

  @override
  String verifyEmailSubtitle(String email) {
    return 'We sent a 6-digit code to $email. Enter it to finish creating your account.';
  }

  @override
  String get verifyCodeLabel => 'Verification code';

  @override
  String get verifyCodeHelper =>
      'Keep this page open. Can\'t find the email? Check your spam folder.';

  @override
  String get verifyCodeIncomplete => 'Enter the 6-digit code.';

  @override
  String get verifyButton => 'Verify email';

  @override
  String get verifyResend => 'Send a new code';

  @override
  String verifyResendIn(int seconds) {
    return 'Send a new code in ${seconds}s';
  }

  @override
  String get verifyChangeEmail => 'Wrong address? Change your email';

  @override
  String get verifyErrorTitle => 'Not verified yet';

  @override
  String get verifyErrorInvalid =>
      'That code isn\'t right. Check it and try again.';

  @override
  String get verifyErrorExpired =>
      'This code no longer works. Request a new one.';

  @override
  String get verifyErrorRestart =>
      'This registration has expired. Go back and register again.';

  @override
  String get verifyErrorTooSoon =>
      'A code was sent recently. Check your inbox, or try again later.';

  @override
  String get verifyErrorNotSent =>
      'We couldn\'t send the email right now. Try again later.';

  @override
  String get verifyErrorOffline =>
      'Can\'t reach the server. Check your connection and try again.';

  @override
  String get registerErrorGeneric => 'Account not created';

  @override
  String get createPinTitle => 'Create PIN';

  @override
  String get createPinHeadline => 'Protect your vault';

  @override
  String get createPinBody =>
      'Create a 7-digit PIN to unlock your encrypted notes.';

  @override
  String get createPinLabel => '7-digit PIN';

  @override
  String get createPinHelper => 'Choose a PIN you\'ll remember.';

  @override
  String get createPinWarning =>
      'This PIN also works on your other devices. It is encrypted before it syncs. Keep it safe.';

  @override
  String get savePin => 'Save PIN';

  @override
  String get pinSaved => 'PIN saved.';

  @override
  String get pinSaveError => 'Couldn\'t save PIN. Try again.';

  @override
  String get enterPinTitle => 'Enter PIN';

  @override
  String get enterPinBody =>
      'Enter your 7-digit PIN to unlock this encrypted note.';

  @override
  String get noPinTitle => 'No PIN yet';

  @override
  String get noPinBody =>
      'Create a PIN first to protect and unlock your notes.';

  @override
  String get wrongPin => 'Incorrect PIN. Try again.';

  @override
  String get cancel => 'Cancel';

  @override
  String get close => 'Close';

  @override
  String get trustLocalEncrypted => 'Encrypted and stored on this device.';

  @override
  String get trustEncryptedSync => 'Notes are encrypted before they sync.';

  @override
  String get vaultTitle => 'Vault';

  @override
  String get newNote => 'New note';

  @override
  String get recycleBin => 'Recycle bin';

  @override
  String get noteEncrypted => 'Encrypted note';

  @override
  String get noteIdShort => 'Note ID';

  @override
  String get lastUnlockedLabel => 'Last unlocked';

  @override
  String get neverUnlocked => 'Never unlocked';

  @override
  String get algorithmLabel => 'Algorithm';

  @override
  String get priorityLabel => 'Priority';

  @override
  String get moveToRecycleTitle => 'Move to recycle bin?';

  @override
  String get moveToRecycleBody =>
      'This note will be moved to the recycle bin. You can restore it later.';

  @override
  String get move => 'Move';

  @override
  String get noteMovedToRecycle => 'Note moved to recycle bin.';

  @override
  String get decryptedNoteTitle => 'Unlocked note';

  @override
  String get decryptedNoteBanner =>
      'This note was unlocked locally on your device.';

  @override
  String get noteContent => 'Note content';

  @override
  String get encryptedOnLabel => 'Encrypted on';

  @override
  String get closeAction => 'Close';

  @override
  String get unlockingNote => 'Unlocking note...';

  @override
  String get couldNotUnlockNote => 'Couldn\'t unlock this note. Try again.';

  @override
  String get details => 'Details';

  @override
  String get createEncryptedNoteTitle => 'Create encrypted note';

  @override
  String get createNoteTrust =>
      'Your note is encrypted on this device before it is saved or synced.';

  @override
  String get secretNoteLabel => 'Secret note';

  @override
  String get secretNoteHint => 'Write the note you want to keep safe...';

  @override
  String get secretNoteHelper => 'Max 1000 characters.';

  @override
  String get noteEmptyError => 'Note can\'t be empty.';

  @override
  String get scheduleSection => 'Unlock schedule (optional)';

  @override
  String get noSchedule => 'No schedule';

  @override
  String get setUnlockSchedule => 'Set unlock schedule';

  @override
  String get scheduleHelper =>
      'If scheduled, this note can only be unlocked during the set time window.';

  @override
  String get pickTime => 'Pick time';

  @override
  String get removeSchedule => 'Remove schedule';

  @override
  String get scheduleFutureError => 'Choose a time in the future.';

  @override
  String get unlockWindowInfo =>
      'Unlock window: last 5 minutes before the expiry time.';

  @override
  String get reminderToggle => 'Remind me';

  @override
  String get reminderHelper =>
      'Local reminder on this device. If OS notifications aren\'t allowed, reminders still appear while the app is open.';

  @override
  String get prioritySection => 'Priority';

  @override
  String get priorityLow => 'Low';

  @override
  String get priorityNormal => 'Normal';

  @override
  String get priorityHigh => 'High';

  @override
  String get priorityCritical => 'Critical';

  @override
  String get encryptAndSave => 'Encrypt & save';

  @override
  String get encrypting => 'Encrypting...';

  @override
  String get noteEncryptedSuccess => 'Note encrypted successfully.';

  @override
  String get noteEncryptFailed => 'Couldn\'t encrypt note. Try again.';

  @override
  String get sessionNotActive => 'Session not active. Please sign in again.';

  @override
  String get scheduleSoonTitle => 'Schedule is very soon';

  @override
  String get scheduleSoonBody =>
      'This schedule is less than 5 minutes away. The note may become ready soon and expire quickly. Continue?';

  @override
  String get continueAction => 'Continue';

  @override
  String get recycleBinTitle => 'Recycle bin';

  @override
  String get recycleInfo =>
      'Notes here can be restored until you delete them permanently.';

  @override
  String get recycleEmptyTitle => 'Recycle bin is empty';

  @override
  String get recycleEmptyBody =>
      'Notes moved here can be restored or permanently deleted.';

  @override
  String get deletedOn => 'Deleted on';

  @override
  String get restore => 'Restore';

  @override
  String get deleteForever => 'Delete permanently';

  @override
  String get restoreSuccess => 'Note restored.';

  @override
  String get deleteForeverTitle => 'Delete this note permanently?';

  @override
  String get deleteForeverBody =>
      'This can\'t be undone. The note will be removed from all your devices.';

  @override
  String get deletedForeverSuccess => 'Note permanently deleted.';

  @override
  String get profileTitle => 'Profile';

  @override
  String get accountSection => 'Account';

  @override
  String get securitySection => 'Security';

  @override
  String get appSection => 'App';

  @override
  String get nameLabel => 'Name';

  @override
  String get notSet => 'Not set';

  @override
  String get pinStatusLabel => 'Vault PIN';

  @override
  String get pinActive => 'Active';

  @override
  String get pinNotSet => 'Not set';

  @override
  String get themeLabel => 'Theme';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get themeSystem => 'System';

  @override
  String get aboutCotton => 'About Cotton';

  @override
  String get signOut => 'Sign out';

  @override
  String get editProfile => 'Edit profile';

  @override
  String get saveChanges => 'Save changes';

  @override
  String get profileUpdated => 'Profile updated.';

  @override
  String get profileUpdateFailed => 'Couldn\'t update profile. Try again.';

  @override
  String get firstNameLabel => 'First name';

  @override
  String get lastNameLabel => 'Last name';

  @override
  String get optional => 'Optional';

  @override
  String get usernameHelper => 'Use a name you\'ll recognize.';

  @override
  String get nameValidation => 'Name can\'t contain special characters.';

  @override
  String get usernameMinValidation => 'Username must be at least 3 characters.';

  @override
  String get encryptionSettingsTitle => 'Encryption settings';

  @override
  String get sensitiveSettings => 'Sensitive settings';

  @override
  String get sensitiveKeyWarning =>
      'The algorithm applies to new notes. Notes you already have keep theirs, and still open.';

  @override
  String get algorithmHelper => 'The algorithm used to encrypt new notes.';

  @override
  String get encryptionKeyLabel => 'Encryption key';

  @override
  String get keyHiddenSafety => 'Hidden for safety';

  @override
  String get reveal => 'Reveal';

  @override
  String get hide => 'Hide';

  @override
  String get generateNewKey => 'Generate new key';

  @override
  String get generateKeyTitle => 'Generate a new encryption key?';

  @override
  String get generateKeyBody =>
      'All your notes on this device will be locked with the new key. They still open as before.';

  @override
  String get newKeyGenerated => 'New encryption key generated.';

  @override
  String get keyGenerateFailed => 'Couldn\'t generate key. Try again.';

  @override
  String get scheduledNotesTitle => 'Scheduled notes';

  @override
  String get noScheduledNotes => 'No scheduled notes';

  @override
  String get noScheduledNotesBody =>
      'Notes with an unlock schedule will appear here.';

  @override
  String get logoutTitle => 'Sign out of Cotton?';

  @override
  String get logoutBody =>
      'You can sign back in anytime. Your encrypted notes stay on this device.';

  @override
  String get lockedBadge => 'Locked';

  @override
  String profileSemantics(String name) {
    return 'Profile: $name';
  }

  @override
  String get changeProfilePhoto => 'Change profile photo';

  @override
  String get takePhoto => 'Take a photo';

  @override
  String get chooseFromGallery => 'Choose from gallery';

  @override
  String get chooseFile => 'Choose a file';

  @override
  String get choosePreset => 'Choose a preset';

  @override
  String get resetAvatar => 'Reset to default';

  @override
  String get avatarPreviewTitle => 'Preview';

  @override
  String get avatarPreviewHint => 'This is how your avatar will look.';

  @override
  String get saveAvatar => 'Save';

  @override
  String get avatarUpdated => 'Profile photo updated.';

  @override
  String get avatarReset => 'Profile photo reset to default.';

  @override
  String get avatarPickFailed => 'Couldn\'t open the image picker. Try again.';

  @override
  String get avatarUpdateFailed => 'Couldn\'t update profile photo. Try again.';

  @override
  String get avatarErrorPermission =>
      'Access denied. Allow photo access in your settings to continue.';

  @override
  String get avatarErrorUnsupported =>
      'This file type isn\'t supported. Choose a JPG, PNG, or WebP image.';

  @override
  String get avatarErrorTooLarge =>
      'This image is too large. Choose a smaller one.';

  @override
  String avatarPresetSemantics(int index) {
    return 'Preset avatar $index';
  }

  @override
  String get syncSection => 'Sync';

  @override
  String get syncIdleTitle => 'Automatic sync';

  @override
  String get syncIdleMessage =>
      'Runs on its own when possible. You can also sync now.';

  @override
  String get syncRunningTitle => 'Syncing…';

  @override
  String get syncRunningMessage => 'You can keep using the app.';

  @override
  String get syncDoneTitle => 'Sync complete';

  @override
  String get syncDoneConflictsTitle => 'Synced with conflicts';

  @override
  String syncCounts(int pushed, int pulled) {
    return 'Uploaded: $pushed · Downloaded: $pulled';
  }

  @override
  String get syncNoChanges => 'Nothing was uploaded or downloaded.';

  @override
  String syncConflicts(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count notes had conflicts and weren\'t uploaded.',
      one: '1 note had a conflict and wasn\'t uploaded.',
    );
    return '$_temp0';
  }

  @override
  String get syncSkippedTitle => 'Nothing synced';

  @override
  String get syncSkippedMessage =>
      'Another sync was already running. Try again in a moment.';

  @override
  String get syncSignedOutTitle => 'Not signed in to sync';

  @override
  String get syncSignedOutMessage =>
      'Sign in again while you\'re online to start syncing. Until then your notes stay on this device only.';

  @override
  String get syncSessionTitle => 'Couldn\'t connect to sync';

  @override
  String get syncSessionMessage =>
      'Check your connection and try again. If this keeps happening, sign in again.';

  @override
  String get syncKeyTitle => 'Sign in again to sync';

  @override
  String get syncKeyMessage =>
      'The key that protects your synced notes isn\'t unlocked on this device. Signing in again unlocks it.';

  @override
  String get syncFailedTitle => 'Sync failed';

  @override
  String get syncFailedMessage =>
      'Your notes are still on this device. Check your connection and try again.';

  @override
  String get syncNow => 'Sync now';

  @override
  String get syncTryAgain => 'Try again';

  @override
  String get syncSignIn => 'Sign in again';

  @override
  String get syncSignInDialogTitle => 'Sign in again?';

  @override
  String get syncSignInDialogMessage =>
      'You\'ll be signed out and taken to the sign-in screen. Your encrypted notes stay on this device.';

  @override
  String get syncNowTooltip => 'Upload your changes and get new ones';

  @override
  String get syncPrivacy =>
      'Only encrypted data is synced. Your secret key is never sent unencrypted.';

  @override
  String get couldNotUnlockNoteBody => 'Please go back and try again.';

  @override
  String get noteKeyMissingBody =>
      'The key for this note is no longer on this device. If the note was synced, it comes back after the next sync.';

  @override
  String get signInEmailHelper =>
      'You sign in with this email. It can\'t be changed here.';

  @override
  String get keyDontShare =>
      'This key locks your notes on this device. It stays in secure storage, so Reveal shows only its fingerprint.';

  @override
  String get exactReminderTitle => 'Get reminders on time?';

  @override
  String get exactReminderBody =>
      'Android may deliver reminders late, after the 5-minute unlock window has closed. Allow alarms and reminders for Cotton to get them on time.';

  @override
  String get notNow => 'Not now';

  @override
  String get openSettings => 'Open settings';

  @override
  String get reminderSoonTitle => 'Scheduled note';

  @override
  String get reminderSoonBody =>
      'A scheduled note will be ready to decrypt in 10 minutes.';

  @override
  String get reminderReadyTitle => 'Scheduled note ready';

  @override
  String reminderReadyBody(String time) {
    return 'Open it before $time. After that it is permanently erased.';
  }
}
