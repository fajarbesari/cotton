import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localization_en.dart';
import 'app_localization_fr.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localization.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('fr'),
  ];

  /// for integer number
  ///
  /// In en, this message translates to:
  /// **'{num}'**
  String numberargument(int num);

  /// for string argument
  ///
  /// In en, this message translates to:
  /// **'{string}'**
  String stringargument(String string);

  /// headline login text
  ///
  /// In en, this message translates to:
  /// **'Welcome to Cotton'**
  String get welcome;

  /// label login text
  ///
  /// In en, this message translates to:
  /// **'Your notes, encrypted and private.'**
  String get spontanious;

  /// title login form
  ///
  /// In en, this message translates to:
  /// **'Sign in to your vault'**
  String get signin;

  /// label username field
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get username;

  /// label password field
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get password;

  /// label login button
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get loginbutton;

  /// label navigate text button register
  ///
  /// In en, this message translates to:
  /// **'Create an account'**
  String get createaccount;

  /// label navigate privacy policy
  ///
  /// In en, this message translates to:
  /// **'Privacy Policy 2026'**
  String get policy;

  /// label application name
  ///
  /// In en, this message translates to:
  /// **'Cotton'**
  String get applicationName;

  /// label application version
  ///
  /// In en, this message translates to:
  /// **'1.0.0'**
  String get applicationVersion;

  /// label legale and lisence
  ///
  /// In en, this message translates to:
  /// **'© 2026 Cotton. All rights reserved.'**
  String get applicationLegalese;

  /// label error password validation
  ///
  /// In en, this message translates to:
  /// **'Password must be at least 8 characters.'**
  String get errorPasswordValidation;

  /// label authentication successful
  ///
  /// In en, this message translates to:
  /// **'Signed in successfully.'**
  String get authenticationsuccessful;

  /// label authentication failed
  ///
  /// In en, this message translates to:
  /// **'Sign-in failed. Check your username and password.'**
  String get authenticationExceptionMessage;

  /// title register form
  ///
  /// In en, this message translates to:
  /// **'Create your account'**
  String get register;

  /// headline text for register
  ///
  /// In en, this message translates to:
  /// **'Start protecting your notes'**
  String get registerheadline;

  /// title text for register title
  ///
  /// In en, this message translates to:
  /// **'Keep private notes only you can unlock.'**
  String get registertitle;

  /// label text register button
  ///
  /// In en, this message translates to:
  /// **'Create account'**
  String get registerbutton;

  /// label empty username validatin
  ///
  /// In en, this message translates to:
  /// **'Username can\'t be empty.'**
  String get emptyUsernameValidation;

  /// label 5 chars username validation
  ///
  /// In en, this message translates to:
  /// **'Username must be at least 5 characters.'**
  String get charUsernameValidation;

  /// label empty password validation
  ///
  /// In en, this message translates to:
  /// **'Password can\'t be empty.'**
  String get emptyPasswordValidation;

  /// label 8 chars password validation
  ///
  /// In en, this message translates to:
  /// **'Password must be at least 8 characters.'**
  String get charPasswordValidation;

  /// label text navigate button register
  ///
  /// In en, this message translates to:
  /// **'Don\'t have an account? Sign up'**
  String get registerNow;

  /// label text for register successful
  ///
  /// In en, this message translates to:
  /// **'Account created successfully.'**
  String get registersuccessful;

  /// label register failed
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t create your account. Please try again.'**
  String get registerfailed;

  /// title pin set up decryption
  ///
  /// In en, this message translates to:
  /// **'Set up your decryption PIN'**
  String get setuppindecryption;

  /// label button navigate create pin
  ///
  /// In en, this message translates to:
  /// **'Create PIN'**
  String get createpinbutton;

  /// label text when pin created successfuly
  ///
  /// In en, this message translates to:
  /// **'PIN created successfully.'**
  String get pincreatesuccessful;

  /// label text when the creation of pin get fails
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t create PIN. Please sign in again.'**
  String get pincreatedfailed;

  /// greeting with day sessions
  ///
  /// In en, this message translates to:
  /// **'Good {date}'**
  String greetingday(DateTime date);

  /// hms system with day session of am/pm
  ///
  /// In en, this message translates to:
  /// **'{date}'**
  String clock(DateTime date);

  /// label username of logged in user
  ///
  /// In en, this message translates to:
  /// **'{username}'**
  String userloggedin(String username);

  /// label text dashboard
  ///
  /// In en, this message translates to:
  /// **'Dashboard'**
  String get dashboard;

  /// title dashboard for total amount cotton created
  ///
  /// In en, this message translates to:
  /// **'Total'**
  String get totalDashboardTitle;

  /// label text for total amount
  ///
  /// In en, this message translates to:
  /// **'Encrypted notes created in this account'**
  String get totalDashboardLabel;

  /// title dashboard for total amount of schedule cotton created
  ///
  /// In en, this message translates to:
  /// **'Scheduled'**
  String get waitingDashboardTitle;

  /// label text for schdule cotton created
  ///
  /// In en, this message translates to:
  /// **'Notes waiting to unlock at the scheduled time'**
  String get waitingDashboardLabel;

  /// title dashboard for total amount of deleted cotton
  ///
  /// In en, this message translates to:
  /// **'Deleted'**
  String get deletedDashboardTitle;

  /// label text for deleted cotton created
  ///
  /// In en, this message translates to:
  /// **'Notes you can still restore'**
  String get deletedDashboardLabel;

  /// title dashboard for total amount of important cotton
  ///
  /// In en, this message translates to:
  /// **'Important'**
  String get importanceDashboardTitle;

  /// label text for important cotton created
  ///
  /// In en, this message translates to:
  /// **'Your highest-priority notes'**
  String get importanceDashboardLabel;

  /// label text to inform when create pin decryption
  ///
  /// In en, this message translates to:
  /// **'Your PIN is required to decrypt notes and protect access to your vault.'**
  String get createpininformation;

  /// label text error empty pin validation
  ///
  /// In en, this message translates to:
  /// **'PIN can\'t be empty.'**
  String get erroremptypinvalidation;

  /// label text error chars pin validation
  ///
  /// In en, this message translates to:
  /// **'PIN must be at least 7 characters.'**
  String get errorcharspinvalidation;

  /// label text encryption
  ///
  /// In en, this message translates to:
  /// **'Encryption'**
  String get encryption;

  /// label text navigate create cotton
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get createcotton;

  /// label text when decryption schedule omited
  ///
  /// In en, this message translates to:
  /// **'Decryption schedule'**
  String get decryptionschedulenonactive;

  /// label text when decryption schedule emited
  ///
  /// In en, this message translates to:
  /// **'Scheduled for {week}, {day} {month} {year} at {hms}'**
  String decryptionscheduleactive(
    DateTime week,
    DateTime day,
    DateTime month,
    DateTime year,
    DateTime hms,
  );

  /// label for importance level on create cotton
  ///
  /// In en, this message translates to:
  /// **'Priority level'**
  String get importancelevel;

  /// label for create encryption button
  ///
  /// In en, this message translates to:
  /// **'Encrypt note'**
  String get encrytionbutton;

  /// label text when create encryption successful
  ///
  /// In en, this message translates to:
  /// **'Note encrypted successfully.'**
  String get encryptionsuccessful;

  /// label text when create encrption get fails
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t encrypt note. Please sign in again.'**
  String get encryptionfailed;

  /// title text for deletion collection item confirmation
  ///
  /// In en, this message translates to:
  /// **'Delete this note?'**
  String get encryptioncollectionitemdeleteconfirmationtitle;

  /// label text for the collection item accepted deletation
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get encryptioncollectionitemdeletionaccepted;

  /// label when collection on empty state
  ///
  /// In en, this message translates to:
  /// **'No encrypted notes yet.'**
  String get emptycollection;

  /// label text for the collection item declined deletation
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get encryptioncollectionitemdeletiondeclined;

  /// title text for encryption collection item
  ///
  /// In en, this message translates to:
  /// **'Last decrypted'**
  String get encryptioncollectionitemlatestdecryptiontitle;

  /// label text for latest decryption on collection item
  ///
  /// In en, this message translates to:
  /// **'{week}, {d} {mmm} {y}'**
  String encryptioncollectionitemlatestdecryptiondatestamp(
    DateTime week,
    DateTime d,
    DateTime mmm,
    DateTime y,
  );

  /// label text for the deleted item in recycle
  ///
  /// In en, this message translates to:
  /// **'Deleted on'**
  String get recycleitemdeletedtitle;

  /// label text date stamp for the deleted item in the recycle
  ///
  /// In en, this message translates to:
  /// **'{week}, {d} {mmm} {y}'**
  String recycledeleteddatestamp(
    DateTime week,
    DateTime d,
    DateTime mmm,
    DateTime y,
  );

  /// label text for tooltip destroy in recycle items
  ///
  /// In en, this message translates to:
  /// **'Delete permanently'**
  String get recycledestroytooltip;

  /// label text for tooltip restore in recycle items
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get recyclerestoretooltip;

  /// label when recycled collection on empty state
  ///
  /// In en, this message translates to:
  /// **'Recycle bin is empty.'**
  String get emptyrecycle;

  /// label text for profile
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get profile;

  /// title text for profile form
  ///
  /// In en, this message translates to:
  /// **'Your details'**
  String get yours;

  /// label text for username on profile form
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get usernameprofile;

  /// label text for firstname on profile form
  ///
  /// In en, this message translates to:
  /// **'First name'**
  String get firstnameprofile;

  /// label text for lastname on profile form
  ///
  /// In en, this message translates to:
  /// **'Last name'**
  String get lastnameprofile;

  /// title text for preferences form
  ///
  /// In en, this message translates to:
  /// **'Preferences'**
  String get preferences;

  /// label text for algorithm on preferences form
  ///
  /// In en, this message translates to:
  /// **'Algorithm'**
  String get algorithmpreferenceslabel;

  /// label text for choosen algorithm
  ///
  /// In en, this message translates to:
  /// **'{algorithm}'**
  String algoritmpreferences(String algorithm);

  /// label text for secret key on preferences form
  ///
  /// In en, this message translates to:
  /// **'Secret key'**
  String get secretkeypreferenceslabel;

  /// label for choosen secret key
  ///
  /// In en, this message translates to:
  /// **'{secretkey}'**
  String secretkeypreferences(String secretkey);

  /// label text for theme mode on preferences form
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get thememodepreferenceslabel;

  /// label text for choosen theme mode
  ///
  /// In en, this message translates to:
  /// **'{thememode}'**
  String thememodepreferences(String thememode);

  /// label text for modify profile on pop menu
  ///
  /// In en, this message translates to:
  /// **'Edit profile'**
  String get modifyprofilepopmenu;

  /// label text for change encryptor on pop menu
  ///
  /// In en, this message translates to:
  /// **'Change encryption settings'**
  String get changeencryptorpopmenu;

  /// label text for about on pop menu
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get aboutpopmenu;

  /// label text for logout on pop menu
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get logoutpopmenu;

  /// title text for modify profile
  ///
  /// In en, this message translates to:
  /// **'Edit profile'**
  String get modifyprofiletitle;

  /// label text for new username field
  ///
  /// In en, this message translates to:
  /// **'New username'**
  String get newusername;

  /// label text for new first name field
  ///
  /// In en, this message translates to:
  /// **'New first name'**
  String get newfirstname;

  /// label text for last name field
  ///
  /// In en, this message translates to:
  /// **'New last name'**
  String get newlastname;

  /// label text for modify username information
  ///
  /// In en, this message translates to:
  /// **'Only change your username if you really need to. You\'ll use it to sign in.'**
  String get modifyusernameinformation;

  /// title text for modify encryptor
  ///
  /// In en, this message translates to:
  /// **'Encryption settings'**
  String get modifyencryptortitle;

  /// label text for algorithm selected
  ///
  /// In en, this message translates to:
  /// **'{algorithm}'**
  String modifyencryptoralgorithmselected(String algorithm);

  /// decription for the chosen algorithm
  ///
  /// In en, this message translates to:
  /// **'{algorithm}'**
  String modifyencryptoralgorithmdescriptionselected(String algorithm);

  /// label text for generate secret key information
  ///
  /// In en, this message translates to:
  /// **'For stronger security, generate a new secret key.'**
  String get modifysecreykeyinformation;

  /// label text for log out confirmation
  ///
  /// In en, this message translates to:
  /// **'Sign out of Cotton?'**
  String get logoutconfirmation;

  /// label text for log out accepted confirmation
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get logoutconfirmationaccepted;

  /// label text for log out declined confirmation
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get logoutconfirmationdeclined;

  /// title text for nearest decryption
  ///
  /// In en, this message translates to:
  /// **'Next unlock'**
  String get nearestdecryption;

  /// label text for nearest decryption
  ///
  /// In en, this message translates to:
  /// **'Time remaining'**
  String get nearestdecryptionhoursremaining;

  /// label text for hours countdown
  ///
  /// In en, this message translates to:
  /// **'{time}'**
  String nearesthourscountdown(String time);

  /// No description provided for @nearestdecryptionsheduleat.
  ///
  /// In en, this message translates to:
  /// **'Unlocks on {week}, {d} {MMM} {yyy}'**
  String nearestdecryptionsheduleat(
    DateTime week,
    DateTime d,
    DateTime MMM,
    DateTime yyy,
  );

  /// title text for latest decryption
  ///
  /// In en, this message translates to:
  /// **'Last decryption'**
  String get latestdecyption;

  /// label text for latest decryption date stamp
  ///
  /// In en, this message translates to:
  /// **'{week}, {d} {mmm} {yyy}'**
  String latestdecryptiondatestamp(
    DateTime week,
    DateTime d,
    DateTime mmm,
    DateTime yyy,
  );

  /// label text for time stamp
  ///
  /// In en, this message translates to:
  /// **'{hms}'**
  String latestdecryptionhours(DateTime hms);

  /// label text for latest decryption codecrypt
  ///
  /// In en, this message translates to:
  /// **'Code: {code}'**
  String latestdecryptioncodecrypt(String code);

  /// No description provided for @vaultOverview.
  ///
  /// In en, this message translates to:
  /// **'Vault overview'**
  String get vaultOverview;

  /// No description provided for @recentActivity.
  ///
  /// In en, this message translates to:
  /// **'Recent activity'**
  String get recentActivity;

  /// No description provided for @needsAttention.
  ///
  /// In en, this message translates to:
  /// **'Needs attention'**
  String get needsAttention;

  /// No description provided for @greetingMorning.
  ///
  /// In en, this message translates to:
  /// **'Good morning'**
  String get greetingMorning;

  /// No description provided for @greetingAfternoon.
  ///
  /// In en, this message translates to:
  /// **'Good afternoon'**
  String get greetingAfternoon;

  /// No description provided for @greetingEvening.
  ///
  /// In en, this message translates to:
  /// **'Good evening'**
  String get greetingEvening;

  /// No description provided for @greetingNight.
  ///
  /// In en, this message translates to:
  /// **'Good night'**
  String get greetingNight;

  /// No description provided for @greetingMorningName.
  ///
  /// In en, this message translates to:
  /// **'Good morning, {name}'**
  String greetingMorningName(String name);

  /// No description provided for @greetingAfternoonName.
  ///
  /// In en, this message translates to:
  /// **'Good afternoon, {name}'**
  String greetingAfternoonName(String name);

  /// No description provided for @greetingEveningName.
  ///
  /// In en, this message translates to:
  /// **'Good evening, {name}'**
  String greetingEveningName(String name);

  /// No description provided for @greetingNightName.
  ///
  /// In en, this message translates to:
  /// **'Good night, {name}'**
  String greetingNightName(String name);

  /// No description provided for @vaultReadySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Your vault is ready.'**
  String get vaultReadySubtitle;

  /// No description provided for @vaultSetupSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Set up your vault PIN to get started.'**
  String get vaultSetupSubtitle;

  /// No description provided for @protectVaultTitle.
  ///
  /// In en, this message translates to:
  /// **'Protect your vault'**
  String get protectVaultTitle;

  /// No description provided for @protectVaultMessage.
  ///
  /// In en, this message translates to:
  /// **'Create a decryption PIN before opening encrypted notes. Your notes stay locked until you do.'**
  String get protectVaultMessage;

  /// No description provided for @vaultProtectedTitle.
  ///
  /// In en, this message translates to:
  /// **'Vault protected'**
  String get vaultProtectedTitle;

  /// No description provided for @vaultProtectedMessage.
  ///
  /// In en, this message translates to:
  /// **'Your decryption PIN is set. Encrypted notes can only be opened with it.'**
  String get vaultProtectedMessage;

  /// No description provided for @statTotalNotes.
  ///
  /// In en, this message translates to:
  /// **'Total notes'**
  String get statTotalNotes;

  /// No description provided for @statTotalNotesDesc.
  ///
  /// In en, this message translates to:
  /// **'Encrypted notes in your vault'**
  String get statTotalNotesDesc;

  /// No description provided for @statScheduled.
  ///
  /// In en, this message translates to:
  /// **'Scheduled'**
  String get statScheduled;

  /// No description provided for @statScheduledDesc.
  ///
  /// In en, this message translates to:
  /// **'Waiting for unlock time'**
  String get statScheduledDesc;

  /// No description provided for @statRecycleBin.
  ///
  /// In en, this message translates to:
  /// **'In recycle bin'**
  String get statRecycleBin;

  /// No description provided for @statRecycleBinDesc.
  ///
  /// In en, this message translates to:
  /// **'Deleted notes you can restore'**
  String get statRecycleBinDesc;

  /// No description provided for @statImportant.
  ///
  /// In en, this message translates to:
  /// **'Important'**
  String get statImportant;

  /// No description provided for @statImportantDesc.
  ///
  /// In en, this message translates to:
  /// **'Marked as high priority'**
  String get statImportantDesc;

  /// No description provided for @lastUnlocked.
  ///
  /// In en, this message translates to:
  /// **'Last unlocked'**
  String get lastUnlocked;

  /// No description provided for @unlockedBadge.
  ///
  /// In en, this message translates to:
  /// **'Unlocked'**
  String get unlockedBadge;

  /// No description provided for @noActivityYet.
  ///
  /// In en, this message translates to:
  /// **'No activity yet'**
  String get noActivityYet;

  /// No description provided for @noActivityYetDesc.
  ///
  /// In en, this message translates to:
  /// **'When you decrypt a note, the last unlock will appear here.'**
  String get noActivityYetDesc;

  /// No description provided for @noteIdLabel.
  ///
  /// In en, this message translates to:
  /// **'Note ID {id}'**
  String noteIdLabel(String id);

  /// No description provided for @vaultEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'Your vault is empty'**
  String get vaultEmptyTitle;

  /// No description provided for @vaultEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Create your first encrypted note. It will be protected and only readable with your PIN.'**
  String get vaultEmptyMessage;

  /// No description provided for @dashboardLoadErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'Could not load vault overview'**
  String get dashboardLoadErrorTitle;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @nextUnlock.
  ///
  /// In en, this message translates to:
  /// **'Next unlock'**
  String get nextUnlock;

  /// No description provided for @unlocksIn.
  ///
  /// In en, this message translates to:
  /// **'Unlocks in'**
  String get unlocksIn;

  /// No description provided for @unlockWindowOpens.
  ///
  /// In en, this message translates to:
  /// **'Unlock window opens {date} at {time}.'**
  String unlockWindowOpens(String date, String time);

  /// No description provided for @unlockWindowOpened.
  ///
  /// In en, this message translates to:
  /// **'Unlock window opened {date} at {time}.'**
  String unlockWindowOpened(String date, String time);

  /// No description provided for @fiveMinuteWarning.
  ///
  /// In en, this message translates to:
  /// **'You\'ll have 5 minutes to decrypt before the note is permanently erased.'**
  String get fiveMinuteWarning;

  /// No description provided for @decryptBeforeErased.
  ///
  /// In en, this message translates to:
  /// **'Decrypt before it\'s erased'**
  String get decryptBeforeErased;

  /// No description provided for @autoErasesIn.
  ///
  /// In en, this message translates to:
  /// **'Auto-erases in'**
  String get autoErasesIn;

  /// No description provided for @decryptNow.
  ///
  /// In en, this message translates to:
  /// **'Decrypt now'**
  String get decryptNow;

  /// No description provided for @scheduledBadge.
  ///
  /// In en, this message translates to:
  /// **'Scheduled'**
  String get scheduledBadge;

  /// No description provided for @readyNowBadge.
  ///
  /// In en, this message translates to:
  /// **'Ready now'**
  String get readyNowBadge;

  /// No description provided for @readyNowBody.
  ///
  /// In en, this message translates to:
  /// **'This note is available to decrypt now. When the timer ends, it will be permanently erased.'**
  String get readyNowBody;

  /// No description provided for @scheduledReadySnack.
  ///
  /// In en, this message translates to:
  /// **'A scheduled note is ready. You have 5 minutes to decrypt it.'**
  String get scheduledReadySnack;

  /// No description provided for @scheduledErasedSnack.
  ///
  /// In en, this message translates to:
  /// **'Scheduled note erased. The unlock window ended.'**
  String get scheduledErasedSnack;

  /// No description provided for @nearestLoadErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'Can\'t load scheduled note'**
  String get nearestLoadErrorTitle;

  /// No description provided for @nearestLoadErrorMessage.
  ///
  /// In en, this message translates to:
  /// **'Check and try again.'**
  String get nearestLoadErrorMessage;

  /// No description provided for @navHome.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get navHome;

  /// No description provided for @navVault.
  ///
  /// In en, this message translates to:
  /// **'Vault'**
  String get navVault;

  /// No description provided for @navProfile.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get navProfile;

  /// No description provided for @loginWelcomeBack.
  ///
  /// In en, this message translates to:
  /// **'Welcome back'**
  String get loginWelcomeBack;

  /// No description provided for @loginSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Sign in with your email to open your encrypted notes.'**
  String get loginSubtitle;

  /// No description provided for @loginPasswordHint.
  ///
  /// In en, this message translates to:
  /// **'Enter your password'**
  String get loginPasswordHint;

  /// No description provided for @loginErrorInvalid.
  ///
  /// In en, this message translates to:
  /// **'Email or password is incorrect. Check both and try again.'**
  String get loginErrorInvalid;

  /// No description provided for @loginErrorGeneric.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Try again.'**
  String get loginErrorGeneric;

  /// No description provided for @loginErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t sign in'**
  String get loginErrorTitle;

  /// No description provided for @loginErrorServer.
  ///
  /// In en, this message translates to:
  /// **'The server couldn\'t sign you in right now. Try again in a few minutes.'**
  String get loginErrorServer;

  /// No description provided for @loginErrorDisabled.
  ///
  /// In en, this message translates to:
  /// **'This account has been disabled. Contact the people who run this service.'**
  String get loginErrorDisabled;

  /// No description provided for @loginErrorSession.
  ///
  /// In en, this message translates to:
  /// **'This device couldn\'t save your session. Allow this app to store data, then try again.'**
  String get loginErrorSession;

  /// No description provided for @loginAccountReadyTitle.
  ///
  /// In en, this message translates to:
  /// **'Your account is ready'**
  String get loginAccountReadyTitle;

  /// No description provided for @loginAccountReadyMessage.
  ///
  /// In en, this message translates to:
  /// **'Sign in to open your notes.'**
  String get loginAccountReadyMessage;

  /// No description provided for @registerLocalTitle.
  ///
  /// In en, this message translates to:
  /// **'Create your account'**
  String get registerLocalTitle;

  /// No description provided for @registerLocalSubtitle.
  ///
  /// In en, this message translates to:
  /// **'We\'ll email you a 6-digit code to confirm your address.'**
  String get registerLocalSubtitle;

  /// No description provided for @registerHaveAccount.
  ///
  /// In en, this message translates to:
  /// **'Already have an account? Sign in'**
  String get registerHaveAccount;

  /// No description provided for @registerPasswordHint.
  ///
  /// In en, this message translates to:
  /// **'Create a password'**
  String get registerPasswordHint;

  /// No description provided for @registerPasswordHelper.
  ///
  /// In en, this message translates to:
  /// **'At least 8 characters. Use something you can remember.'**
  String get registerPasswordHelper;

  /// No description provided for @emailLabel.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get emailLabel;

  /// No description provided for @emailHint.
  ///
  /// In en, this message translates to:
  /// **'name@example.com'**
  String get emailHint;

  /// No description provided for @emailHelper.
  ///
  /// In en, this message translates to:
  /// **'You\'ll use it to sign in on any device.'**
  String get emailHelper;

  /// No description provided for @emailEmptyValidation.
  ///
  /// In en, this message translates to:
  /// **'Email can\'t be empty.'**
  String get emailEmptyValidation;

  /// No description provided for @emailInvalidValidation.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid email address, like name@example.com.'**
  String get emailInvalidValidation;

  /// No description provided for @registerErrorEmailTaken.
  ///
  /// In en, this message translates to:
  /// **'This email is already registered. Sign in instead.'**
  String get registerErrorEmailTaken;

  /// No description provided for @registerErrorRejected.
  ///
  /// In en, this message translates to:
  /// **'The server didn\'t accept this registration. Try again later.'**
  String get registerErrorRejected;

  /// No description provided for @verifyEmailTitle.
  ///
  /// In en, this message translates to:
  /// **'Check your email'**
  String get verifyEmailTitle;

  /// No description provided for @verifyEmailSubtitle.
  ///
  /// In en, this message translates to:
  /// **'We sent a 6-digit code to {email}. Enter it to finish creating your account.'**
  String verifyEmailSubtitle(String email);

  /// No description provided for @verifyCodeLabel.
  ///
  /// In en, this message translates to:
  /// **'Verification code'**
  String get verifyCodeLabel;

  /// No description provided for @verifyCodeHelper.
  ///
  /// In en, this message translates to:
  /// **'Keep this page open. Can\'t find the email? Check your spam folder.'**
  String get verifyCodeHelper;

  /// No description provided for @verifyCodeIncomplete.
  ///
  /// In en, this message translates to:
  /// **'Enter the 6-digit code.'**
  String get verifyCodeIncomplete;

  /// No description provided for @verifyButton.
  ///
  /// In en, this message translates to:
  /// **'Verify email'**
  String get verifyButton;

  /// No description provided for @verifyResend.
  ///
  /// In en, this message translates to:
  /// **'Send a new code'**
  String get verifyResend;

  /// No description provided for @verifyResendIn.
  ///
  /// In en, this message translates to:
  /// **'Send a new code in {seconds}s'**
  String verifyResendIn(int seconds);

  /// No description provided for @verifyChangeEmail.
  ///
  /// In en, this message translates to:
  /// **'Wrong address? Change your email'**
  String get verifyChangeEmail;

  /// No description provided for @verifyErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'Not verified yet'**
  String get verifyErrorTitle;

  /// No description provided for @verifyErrorInvalid.
  ///
  /// In en, this message translates to:
  /// **'That code isn\'t right. Check it and try again.'**
  String get verifyErrorInvalid;

  /// No description provided for @verifyErrorExpired.
  ///
  /// In en, this message translates to:
  /// **'This code no longer works. Request a new one.'**
  String get verifyErrorExpired;

  /// No description provided for @verifyErrorRestart.
  ///
  /// In en, this message translates to:
  /// **'This registration has expired. Go back and register again.'**
  String get verifyErrorRestart;

  /// No description provided for @verifyErrorTooSoon.
  ///
  /// In en, this message translates to:
  /// **'A code was sent recently. Check your inbox, or try again later.'**
  String get verifyErrorTooSoon;

  /// No description provided for @verifyErrorNotSent.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t send the email right now. Try again later.'**
  String get verifyErrorNotSent;

  /// No description provided for @verifyErrorOffline.
  ///
  /// In en, this message translates to:
  /// **'Can\'t reach the server. Check your connection and try again.'**
  String get verifyErrorOffline;

  /// No description provided for @registerErrorGeneric.
  ///
  /// In en, this message translates to:
  /// **'Account not created'**
  String get registerErrorGeneric;

  /// No description provided for @createPinTitle.
  ///
  /// In en, this message translates to:
  /// **'Create PIN'**
  String get createPinTitle;

  /// No description provided for @createPinHeadline.
  ///
  /// In en, this message translates to:
  /// **'Protect your vault'**
  String get createPinHeadline;

  /// No description provided for @createPinBody.
  ///
  /// In en, this message translates to:
  /// **'Create a 7-digit PIN to unlock your encrypted notes.'**
  String get createPinBody;

  /// No description provided for @createPinLabel.
  ///
  /// In en, this message translates to:
  /// **'7-digit PIN'**
  String get createPinLabel;

  /// No description provided for @createPinHelper.
  ///
  /// In en, this message translates to:
  /// **'Choose a PIN you\'ll remember.'**
  String get createPinHelper;

  /// No description provided for @createPinWarning.
  ///
  /// In en, this message translates to:
  /// **'This PIN also works on your other devices. It is encrypted before it syncs. Keep it safe.'**
  String get createPinWarning;

  /// No description provided for @savePin.
  ///
  /// In en, this message translates to:
  /// **'Save PIN'**
  String get savePin;

  /// No description provided for @pinSaved.
  ///
  /// In en, this message translates to:
  /// **'PIN saved.'**
  String get pinSaved;

  /// No description provided for @pinSaveError.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save PIN. Try again.'**
  String get pinSaveError;

  /// No description provided for @enterPinTitle.
  ///
  /// In en, this message translates to:
  /// **'Enter PIN'**
  String get enterPinTitle;

  /// No description provided for @enterPinBody.
  ///
  /// In en, this message translates to:
  /// **'Enter your 7-digit PIN to unlock this encrypted note.'**
  String get enterPinBody;

  /// No description provided for @noPinTitle.
  ///
  /// In en, this message translates to:
  /// **'No PIN yet'**
  String get noPinTitle;

  /// No description provided for @noPinBody.
  ///
  /// In en, this message translates to:
  /// **'Create a PIN first to protect and unlock your notes.'**
  String get noPinBody;

  /// No description provided for @wrongPin.
  ///
  /// In en, this message translates to:
  /// **'Incorrect PIN. Try again.'**
  String get wrongPin;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @trustLocalEncrypted.
  ///
  /// In en, this message translates to:
  /// **'Encrypted and stored on this device.'**
  String get trustLocalEncrypted;

  /// No description provided for @trustEncryptedSync.
  ///
  /// In en, this message translates to:
  /// **'Notes are encrypted before they sync.'**
  String get trustEncryptedSync;

  /// No description provided for @vaultTitle.
  ///
  /// In en, this message translates to:
  /// **'Vault'**
  String get vaultTitle;

  /// No description provided for @newNote.
  ///
  /// In en, this message translates to:
  /// **'New note'**
  String get newNote;

  /// No description provided for @recycleBin.
  ///
  /// In en, this message translates to:
  /// **'Recycle bin'**
  String get recycleBin;

  /// No description provided for @noteEncrypted.
  ///
  /// In en, this message translates to:
  /// **'Encrypted note'**
  String get noteEncrypted;

  /// No description provided for @noteIdShort.
  ///
  /// In en, this message translates to:
  /// **'Note ID'**
  String get noteIdShort;

  /// No description provided for @lastUnlockedLabel.
  ///
  /// In en, this message translates to:
  /// **'Last unlocked'**
  String get lastUnlockedLabel;

  /// No description provided for @neverUnlocked.
  ///
  /// In en, this message translates to:
  /// **'Never unlocked'**
  String get neverUnlocked;

  /// No description provided for @algorithmLabel.
  ///
  /// In en, this message translates to:
  /// **'Algorithm'**
  String get algorithmLabel;

  /// No description provided for @priorityLabel.
  ///
  /// In en, this message translates to:
  /// **'Priority'**
  String get priorityLabel;

  /// No description provided for @moveToRecycleTitle.
  ///
  /// In en, this message translates to:
  /// **'Move to recycle bin?'**
  String get moveToRecycleTitle;

  /// No description provided for @moveToRecycleBody.
  ///
  /// In en, this message translates to:
  /// **'This note will be moved to the recycle bin. You can restore it later.'**
  String get moveToRecycleBody;

  /// No description provided for @move.
  ///
  /// In en, this message translates to:
  /// **'Move'**
  String get move;

  /// No description provided for @noteMovedToRecycle.
  ///
  /// In en, this message translates to:
  /// **'Note moved to recycle bin.'**
  String get noteMovedToRecycle;

  /// No description provided for @decryptedNoteTitle.
  ///
  /// In en, this message translates to:
  /// **'Unlocked note'**
  String get decryptedNoteTitle;

  /// No description provided for @decryptedNoteBanner.
  ///
  /// In en, this message translates to:
  /// **'This note was unlocked locally on your device.'**
  String get decryptedNoteBanner;

  /// No description provided for @noteContent.
  ///
  /// In en, this message translates to:
  /// **'Note content'**
  String get noteContent;

  /// No description provided for @encryptedOnLabel.
  ///
  /// In en, this message translates to:
  /// **'Encrypted on'**
  String get encryptedOnLabel;

  /// No description provided for @closeAction.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get closeAction;

  /// No description provided for @unlockingNote.
  ///
  /// In en, this message translates to:
  /// **'Unlocking note...'**
  String get unlockingNote;

  /// No description provided for @couldNotUnlockNote.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t unlock this note. Try again.'**
  String get couldNotUnlockNote;

  /// No description provided for @details.
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get details;

  /// No description provided for @createEncryptedNoteTitle.
  ///
  /// In en, this message translates to:
  /// **'Create encrypted note'**
  String get createEncryptedNoteTitle;

  /// No description provided for @createNoteTrust.
  ///
  /// In en, this message translates to:
  /// **'Your note is encrypted on this device before it is saved or synced.'**
  String get createNoteTrust;

  /// No description provided for @secretNoteLabel.
  ///
  /// In en, this message translates to:
  /// **'Secret note'**
  String get secretNoteLabel;

  /// No description provided for @secretNoteHint.
  ///
  /// In en, this message translates to:
  /// **'Write the note you want to keep safe...'**
  String get secretNoteHint;

  /// No description provided for @secretNoteHelper.
  ///
  /// In en, this message translates to:
  /// **'Max 1000 characters.'**
  String get secretNoteHelper;

  /// No description provided for @noteEmptyError.
  ///
  /// In en, this message translates to:
  /// **'Note can\'t be empty.'**
  String get noteEmptyError;

  /// No description provided for @scheduleSection.
  ///
  /// In en, this message translates to:
  /// **'Unlock schedule (optional)'**
  String get scheduleSection;

  /// No description provided for @noSchedule.
  ///
  /// In en, this message translates to:
  /// **'No schedule'**
  String get noSchedule;

  /// No description provided for @setUnlockSchedule.
  ///
  /// In en, this message translates to:
  /// **'Set unlock schedule'**
  String get setUnlockSchedule;

  /// No description provided for @scheduleHelper.
  ///
  /// In en, this message translates to:
  /// **'If scheduled, this note can only be unlocked during the set time window.'**
  String get scheduleHelper;

  /// No description provided for @pickTime.
  ///
  /// In en, this message translates to:
  /// **'Pick time'**
  String get pickTime;

  /// No description provided for @removeSchedule.
  ///
  /// In en, this message translates to:
  /// **'Remove schedule'**
  String get removeSchedule;

  /// No description provided for @scheduleFutureError.
  ///
  /// In en, this message translates to:
  /// **'Choose a time in the future.'**
  String get scheduleFutureError;

  /// No description provided for @unlockWindowInfo.
  ///
  /// In en, this message translates to:
  /// **'Unlock window: last 5 minutes before the expiry time.'**
  String get unlockWindowInfo;

  /// No description provided for @reminderToggle.
  ///
  /// In en, this message translates to:
  /// **'Remind me'**
  String get reminderToggle;

  /// No description provided for @reminderHelper.
  ///
  /// In en, this message translates to:
  /// **'Local reminder on this device. If OS notifications aren\'t allowed, reminders still appear while the app is open.'**
  String get reminderHelper;

  /// No description provided for @prioritySection.
  ///
  /// In en, this message translates to:
  /// **'Priority'**
  String get prioritySection;

  /// No description provided for @priorityLow.
  ///
  /// In en, this message translates to:
  /// **'Low'**
  String get priorityLow;

  /// No description provided for @priorityNormal.
  ///
  /// In en, this message translates to:
  /// **'Normal'**
  String get priorityNormal;

  /// No description provided for @priorityHigh.
  ///
  /// In en, this message translates to:
  /// **'High'**
  String get priorityHigh;

  /// No description provided for @priorityCritical.
  ///
  /// In en, this message translates to:
  /// **'Critical'**
  String get priorityCritical;

  /// No description provided for @encryptAndSave.
  ///
  /// In en, this message translates to:
  /// **'Encrypt & save'**
  String get encryptAndSave;

  /// No description provided for @encrypting.
  ///
  /// In en, this message translates to:
  /// **'Encrypting...'**
  String get encrypting;

  /// No description provided for @noteEncryptedSuccess.
  ///
  /// In en, this message translates to:
  /// **'Note encrypted successfully.'**
  String get noteEncryptedSuccess;

  /// No description provided for @noteEncryptFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t encrypt note. Try again.'**
  String get noteEncryptFailed;

  /// No description provided for @sessionNotActive.
  ///
  /// In en, this message translates to:
  /// **'Session not active. Please sign in again.'**
  String get sessionNotActive;

  /// No description provided for @scheduleSoonTitle.
  ///
  /// In en, this message translates to:
  /// **'Schedule is very soon'**
  String get scheduleSoonTitle;

  /// No description provided for @scheduleSoonBody.
  ///
  /// In en, this message translates to:
  /// **'This schedule is less than 5 minutes away. The note may become ready soon and expire quickly. Continue?'**
  String get scheduleSoonBody;

  /// No description provided for @continueAction.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get continueAction;

  /// No description provided for @recycleBinTitle.
  ///
  /// In en, this message translates to:
  /// **'Recycle bin'**
  String get recycleBinTitle;

  /// No description provided for @recycleInfo.
  ///
  /// In en, this message translates to:
  /// **'Notes here can be restored until you delete them permanently.'**
  String get recycleInfo;

  /// No description provided for @recycleEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'Recycle bin is empty'**
  String get recycleEmptyTitle;

  /// No description provided for @recycleEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Notes moved here can be restored or permanently deleted.'**
  String get recycleEmptyBody;

  /// No description provided for @deletedOn.
  ///
  /// In en, this message translates to:
  /// **'Deleted on'**
  String get deletedOn;

  /// No description provided for @restore.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get restore;

  /// No description provided for @deleteForever.
  ///
  /// In en, this message translates to:
  /// **'Delete permanently'**
  String get deleteForever;

  /// No description provided for @restoreSuccess.
  ///
  /// In en, this message translates to:
  /// **'Note restored.'**
  String get restoreSuccess;

  /// No description provided for @deleteForeverTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete this note permanently?'**
  String get deleteForeverTitle;

  /// No description provided for @deleteForeverBody.
  ///
  /// In en, this message translates to:
  /// **'This can\'t be undone. The note will be removed from all your devices.'**
  String get deleteForeverBody;

  /// No description provided for @deletedForeverSuccess.
  ///
  /// In en, this message translates to:
  /// **'Note permanently deleted.'**
  String get deletedForeverSuccess;

  /// No description provided for @profileTitle.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get profileTitle;

  /// No description provided for @accountSection.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get accountSection;

  /// No description provided for @securitySection.
  ///
  /// In en, this message translates to:
  /// **'Security'**
  String get securitySection;

  /// No description provided for @appSection.
  ///
  /// In en, this message translates to:
  /// **'App'**
  String get appSection;

  /// No description provided for @nameLabel.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get nameLabel;

  /// No description provided for @notSet.
  ///
  /// In en, this message translates to:
  /// **'Not set'**
  String get notSet;

  /// No description provided for @pinStatusLabel.
  ///
  /// In en, this message translates to:
  /// **'Vault PIN'**
  String get pinStatusLabel;

  /// No description provided for @pinActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get pinActive;

  /// No description provided for @pinNotSet.
  ///
  /// In en, this message translates to:
  /// **'Not set'**
  String get pinNotSet;

  /// No description provided for @themeLabel.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get themeLabel;

  /// No description provided for @themeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeDark;

  /// No description provided for @themeSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get themeSystem;

  /// No description provided for @aboutCotton.
  ///
  /// In en, this message translates to:
  /// **'About Cotton'**
  String get aboutCotton;

  /// No description provided for @signOut.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get signOut;

  /// No description provided for @editProfile.
  ///
  /// In en, this message translates to:
  /// **'Edit profile'**
  String get editProfile;

  /// No description provided for @saveChanges.
  ///
  /// In en, this message translates to:
  /// **'Save changes'**
  String get saveChanges;

  /// No description provided for @profileUpdated.
  ///
  /// In en, this message translates to:
  /// **'Profile updated.'**
  String get profileUpdated;

  /// No description provided for @profileUpdateFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t update profile. Try again.'**
  String get profileUpdateFailed;

  /// No description provided for @firstNameLabel.
  ///
  /// In en, this message translates to:
  /// **'First name'**
  String get firstNameLabel;

  /// No description provided for @lastNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Last name'**
  String get lastNameLabel;

  /// No description provided for @optional.
  ///
  /// In en, this message translates to:
  /// **'Optional'**
  String get optional;

  /// No description provided for @usernameHelper.
  ///
  /// In en, this message translates to:
  /// **'Use a name you\'ll recognize.'**
  String get usernameHelper;

  /// No description provided for @nameValidation.
  ///
  /// In en, this message translates to:
  /// **'Name can\'t contain special characters.'**
  String get nameValidation;

  /// No description provided for @usernameMinValidation.
  ///
  /// In en, this message translates to:
  /// **'Username must be at least 3 characters.'**
  String get usernameMinValidation;

  /// No description provided for @encryptionSettingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Encryption settings'**
  String get encryptionSettingsTitle;

  /// No description provided for @sensitiveSettings.
  ///
  /// In en, this message translates to:
  /// **'Sensitive settings'**
  String get sensitiveSettings;

  /// No description provided for @sensitiveKeyWarning.
  ///
  /// In en, this message translates to:
  /// **'The algorithm applies to new notes. Notes you already have keep theirs, and still open.'**
  String get sensitiveKeyWarning;

  /// No description provided for @algorithmHelper.
  ///
  /// In en, this message translates to:
  /// **'The algorithm used to encrypt new notes.'**
  String get algorithmHelper;

  /// No description provided for @encryptionKeyLabel.
  ///
  /// In en, this message translates to:
  /// **'Encryption key'**
  String get encryptionKeyLabel;

  /// No description provided for @keyHiddenSafety.
  ///
  /// In en, this message translates to:
  /// **'Hidden for safety'**
  String get keyHiddenSafety;

  /// No description provided for @reveal.
  ///
  /// In en, this message translates to:
  /// **'Reveal'**
  String get reveal;

  /// No description provided for @hide.
  ///
  /// In en, this message translates to:
  /// **'Hide'**
  String get hide;

  /// No description provided for @generateNewKey.
  ///
  /// In en, this message translates to:
  /// **'Generate new key'**
  String get generateNewKey;

  /// No description provided for @generateKeyTitle.
  ///
  /// In en, this message translates to:
  /// **'Generate a new encryption key?'**
  String get generateKeyTitle;

  /// No description provided for @generateKeyBody.
  ///
  /// In en, this message translates to:
  /// **'All your notes on this device will be locked with the new key. They still open as before.'**
  String get generateKeyBody;

  /// No description provided for @newKeyGenerated.
  ///
  /// In en, this message translates to:
  /// **'New encryption key generated.'**
  String get newKeyGenerated;

  /// No description provided for @keyGenerateFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t generate key. Try again.'**
  String get keyGenerateFailed;

  /// No description provided for @scheduledNotesTitle.
  ///
  /// In en, this message translates to:
  /// **'Scheduled notes'**
  String get scheduledNotesTitle;

  /// No description provided for @noScheduledNotes.
  ///
  /// In en, this message translates to:
  /// **'No scheduled notes'**
  String get noScheduledNotes;

  /// No description provided for @noScheduledNotesBody.
  ///
  /// In en, this message translates to:
  /// **'Notes with an unlock schedule will appear here.'**
  String get noScheduledNotesBody;

  /// No description provided for @logoutTitle.
  ///
  /// In en, this message translates to:
  /// **'Sign out of Cotton?'**
  String get logoutTitle;

  /// No description provided for @logoutBody.
  ///
  /// In en, this message translates to:
  /// **'You can sign back in anytime. Your encrypted notes stay on this device.'**
  String get logoutBody;

  /// No description provided for @lockedBadge.
  ///
  /// In en, this message translates to:
  /// **'Locked'**
  String get lockedBadge;

  /// No description provided for @profileSemantics.
  ///
  /// In en, this message translates to:
  /// **'Profile: {name}'**
  String profileSemantics(String name);

  /// Entry point label, tooltip and picker title for changing the profile avatar
  ///
  /// In en, this message translates to:
  /// **'Change profile photo'**
  String get changeProfilePhoto;

  /// Avatar source option that opens the camera
  ///
  /// In en, this message translates to:
  /// **'Take a photo'**
  String get takePhoto;

  /// Avatar source option that opens the photo gallery
  ///
  /// In en, this message translates to:
  /// **'Choose from gallery'**
  String get chooseFromGallery;

  /// Avatar source option that opens the file picker
  ///
  /// In en, this message translates to:
  /// **'Choose a file'**
  String get chooseFile;

  /// Avatar option that opens the preset avatar grid
  ///
  /// In en, this message translates to:
  /// **'Choose a preset'**
  String get choosePreset;

  /// Avatar action that restores the default preset avatar
  ///
  /// In en, this message translates to:
  /// **'Reset to default'**
  String get resetAvatar;

  /// Title of the avatar preview before saving
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get avatarPreviewTitle;

  /// Caption under the avatar preview
  ///
  /// In en, this message translates to:
  /// **'This is how your avatar will look.'**
  String get avatarPreviewHint;

  /// Confirm button that saves the picked avatar
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get saveAvatar;

  /// Snackbar shown after the avatar was saved or a preset applied
  ///
  /// In en, this message translates to:
  /// **'Profile photo updated.'**
  String get avatarUpdated;

  /// Snackbar shown after resetting the avatar
  ///
  /// In en, this message translates to:
  /// **'Profile photo reset to default.'**
  String get avatarReset;

  /// Snackbar shown when the gallery/camera/file picker fails
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open the image picker. Try again.'**
  String get avatarPickFailed;

  /// Error shown when saving the avatar fails
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t update profile photo. Try again.'**
  String get avatarUpdateFailed;

  /// Error shown when the camera or gallery permission was denied
  ///
  /// In en, this message translates to:
  /// **'Access denied. Allow photo access in your settings to continue.'**
  String get avatarErrorPermission;

  /// Error shown when the picked file cannot be used as an avatar
  ///
  /// In en, this message translates to:
  /// **'This file type isn\'t supported. Choose a JPG, PNG, or WebP image.'**
  String get avatarErrorUnsupported;

  /// Error shown when the picked image exceeds the size limit
  ///
  /// In en, this message translates to:
  /// **'This image is too large. Choose a smaller one.'**
  String get avatarErrorTooLarge;

  /// Semantics label for each preset avatar in the grid
  ///
  /// In en, this message translates to:
  /// **'Preset avatar {index}'**
  String avatarPresetSemantics(int index);

  /// Section title on the profile screen
  ///
  /// In en, this message translates to:
  /// **'Sync'**
  String get syncSection;

  /// Sync card title before any manual sync
  ///
  /// In en, this message translates to:
  /// **'Automatic sync'**
  String get syncIdleTitle;

  /// Sync card text before any manual sync
  ///
  /// In en, this message translates to:
  /// **'Runs on its own when possible. You can also sync now.'**
  String get syncIdleMessage;

  /// Sync card title while a sync runs
  ///
  /// In en, this message translates to:
  /// **'Syncing…'**
  String get syncRunningTitle;

  /// Sync card text while a sync runs
  ///
  /// In en, this message translates to:
  /// **'You can keep using the app.'**
  String get syncRunningMessage;

  /// Sync card title after a successful sync
  ///
  /// In en, this message translates to:
  /// **'Sync complete'**
  String get syncDoneTitle;

  /// Sync card title after a sync in which some notes conflicted
  ///
  /// In en, this message translates to:
  /// **'Synced with conflicts'**
  String get syncDoneConflictsTitle;

  /// How many notes a sync sent and received
  ///
  /// In en, this message translates to:
  /// **'Uploaded: {pushed} · Downloaded: {pulled}'**
  String syncCounts(int pushed, int pulled);

  /// Shown when a successful sync sent and received no notes
  ///
  /// In en, this message translates to:
  /// **'Nothing was uploaded or downloaded.'**
  String get syncNoChanges;

  /// How many notes the server did not accept because of a conflict
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 note had a conflict and wasn\'t uploaded.} other{{count} notes had conflicts and weren\'t uploaded.}}'**
  String syncConflicts(int count);

  /// Sync card title when the sync was skipped without a stated reason
  ///
  /// In en, this message translates to:
  /// **'Nothing synced'**
  String get syncSkippedTitle;

  /// Sync card text when the sync was skipped without a stated reason
  ///
  /// In en, this message translates to:
  /// **'Another sync was already running. Try again in a moment.'**
  String get syncSkippedMessage;

  /// Sync status: the account has no session with the sync service on this device
  ///
  /// In en, this message translates to:
  /// **'Not signed in to sync'**
  String get syncSignedOutTitle;

  /// Explains how to start syncing
  ///
  /// In en, this message translates to:
  /// **'Sign in again while you\'re online to start syncing. Until then your notes stay on this device only.'**
  String get syncSignedOutMessage;

  /// Sync card title when the session could not be renewed
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t connect to sync'**
  String get syncSessionTitle;

  /// Sync card text when the session could not be renewed
  ///
  /// In en, this message translates to:
  /// **'Check your connection and try again. If this keeps happening, sign in again.'**
  String get syncSessionMessage;

  /// Sync card title when the account key is not unlocked on this device
  ///
  /// In en, this message translates to:
  /// **'Sign in again to sync'**
  String get syncKeyTitle;

  /// Sync card text when the account key is not unlocked on this device
  ///
  /// In en, this message translates to:
  /// **'The key that protects your synced notes isn\'t unlocked on this device. Signing in again unlocks it.'**
  String get syncKeyMessage;

  /// Sync card title after an error
  ///
  /// In en, this message translates to:
  /// **'Sync failed'**
  String get syncFailedTitle;

  /// Sync card text after an error
  ///
  /// In en, this message translates to:
  /// **'Your notes are still on this device. Check your connection and try again.'**
  String get syncFailedMessage;

  /// Button that starts a sync
  ///
  /// In en, this message translates to:
  /// **'Sync now'**
  String get syncNow;

  /// Button that repeats a sync that failed or was skipped
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get syncTryAgain;

  /// Button that signs out, to sign in again and unlock the account key
  ///
  /// In en, this message translates to:
  /// **'Sign in again'**
  String get syncSignIn;

  /// Title of the confirmation before signing out to sign in again
  ///
  /// In en, this message translates to:
  /// **'Sign in again?'**
  String get syncSignInDialogTitle;

  /// Text of the confirmation before signing out to sign in again
  ///
  /// In en, this message translates to:
  /// **'You\'ll be signed out and taken to the sign-in screen. Your encrypted notes stay on this device.'**
  String get syncSignInDialogMessage;

  /// Tooltip of the sync button on desktop
  ///
  /// In en, this message translates to:
  /// **'Upload your changes and get new ones'**
  String get syncNowTooltip;

  /// Privacy note under the sync status
  ///
  /// In en, this message translates to:
  /// **'Only encrypted data is synced. Your secret key is never sent unencrypted.'**
  String get syncPrivacy;

  /// Shown when a note could not be decrypted
  ///
  /// In en, this message translates to:
  /// **'Please go back and try again.'**
  String get couldNotUnlockNoteBody;

  /// Shown when a note cannot be opened because its key is gone
  ///
  /// In en, this message translates to:
  /// **'The key for this note is no longer on this device. If the note was synced, it comes back after the next sync.'**
  String get noteKeyMissingBody;

  /// Under the read-only email in Edit profile
  ///
  /// In en, this message translates to:
  /// **'You sign in with this email. It can\'t be changed here.'**
  String get signInEmailHelper;

  /// Above the encryption key
  ///
  /// In en, this message translates to:
  /// **'This key locks your notes on this device. It stays in secure storage, so Reveal shows only its fingerprint.'**
  String get keyDontShare;

  /// Asks for Android's exact alarm permission
  ///
  /// In en, this message translates to:
  /// **'Get reminders on time?'**
  String get exactReminderTitle;

  /// Explains Android's exact alarm permission
  ///
  /// In en, this message translates to:
  /// **'Android may deliver reminders late, after the 5-minute unlock window has closed. Allow alarms and reminders for Cotton to get them on time.'**
  String get exactReminderBody;

  /// Declines an optional permission
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get notNow;

  /// Opens the Android settings
  ///
  /// In en, this message translates to:
  /// **'Open settings'**
  String get openSettings;

  /// Title of the notification 10 minutes before a note is ready
  ///
  /// In en, this message translates to:
  /// **'Scheduled note'**
  String get reminderSoonTitle;

  /// Notification 10 minutes before a note is ready
  ///
  /// In en, this message translates to:
  /// **'A scheduled note will be ready to decrypt in 10 minutes.'**
  String get reminderSoonBody;

  /// Title of the notification when a note is ready
  ///
  /// In en, this message translates to:
  /// **'Scheduled note ready'**
  String get reminderReadyTitle;

  /// Notification when a note is ready; time is when it is erased
  ///
  /// In en, this message translates to:
  /// **'Open it before {time}. After that it is permanently erased.'**
  String reminderReadyBody(String time);
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'fr'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'fr':
      return AppLocalizationsFr();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
