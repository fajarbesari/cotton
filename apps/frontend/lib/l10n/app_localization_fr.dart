// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localization.dart';

// ignore_for_file: type=lint

/// The translations for French (`fr`).
class AppLocalizationsFr extends AppLocalizations {
  AppLocalizationsFr([String locale = 'fr']) : super(locale);

  @override
  String numberargument(int num) {
    return '$num';
  }

  @override
  String stringargument(String string) {
    return '$string';
  }

  @override
  String get welcome => 'Bienvenue sur Cotton';

  @override
  String get spontanious => 'Vos notes, chiffrées et privées.';

  @override
  String get signin => 'Connectez-vous à votre coffre';

  @override
  String get username => 'Nom d\'utilisateur';

  @override
  String get password => 'Mot de passe';

  @override
  String get loginbutton => 'Se connecter';

  @override
  String get createaccount => 'Créer un compte';

  @override
  String get policy => 'Politique de confidentialité 2026';

  @override
  String get applicationName => 'Cotton';

  @override
  String get applicationVersion => '1.0.0';

  @override
  String get applicationLegalese => '© 2026 Cotton. Tous droits réservés.';

  @override
  String get errorPasswordValidation =>
      'Le mot de passe doit contenir au moins 8 caractères.';

  @override
  String get authenticationsuccessful => 'Connexion réussie.';

  @override
  String get authenticationExceptionMessage =>
      'Échec de la connexion. Vérifiez votre nom d\'utilisateur et votre mot de passe.';

  @override
  String get register => 'Créez votre compte';

  @override
  String get registerheadline => 'Commencez à protéger vos notes';

  @override
  String get registertitle =>
      'Gardez des notes privées que vous seul pouvez déverrouiller.';

  @override
  String get registerbutton => 'Créer un compte';

  @override
  String get emptyUsernameValidation =>
      'Le nom d\'utilisateur ne peut pas être vide.';

  @override
  String get charUsernameValidation =>
      'Le nom d\'utilisateur doit contenir au moins 5 caractères.';

  @override
  String get emptyPasswordValidation =>
      'Le mot de passe ne peut pas être vide.';

  @override
  String get charPasswordValidation =>
      'Le mot de passe doit contenir au moins 8 caractères.';

  @override
  String get registerNow => 'Pas de compte ? Inscrivez-vous';

  @override
  String get registersuccessful => 'Compte créé avec succès.';

  @override
  String get registerfailed =>
      'Impossible de créer le compte. Veuillez réessayer.';

  @override
  String get setuppindecryption => 'Configurez votre code PIN de déchiffrement';

  @override
  String get createpinbutton => 'Créer le PIN';

  @override
  String get pincreatesuccessful => 'PIN créé avec succès.';

  @override
  String get pincreatedfailed =>
      'Impossible de créer le PIN. Veuillez vous reconnecter.';

  @override
  String greetingday(DateTime date) {
    final intl.DateFormat dateDateFormat = intl.DateFormat.Hms(localeName);
    final String dateString = dateDateFormat.format(date);

    return 'bon $dateString';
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
  String get dashboard => 'Tableau de bord';

  @override
  String get totalDashboardTitle => 'Total';

  @override
  String get totalDashboardLabel => 'Notes chiffrées créées dans ce compte';

  @override
  String get waitingDashboardTitle => 'Planifiées';

  @override
  String get waitingDashboardLabel =>
      'Notes en attente de déverrouillage à l\'heure prévue';

  @override
  String get deletedDashboardTitle => 'Supprimées';

  @override
  String get deletedDashboardLabel => 'Notes que vous pouvez encore restaurer';

  @override
  String get importanceDashboardTitle => 'Importantes';

  @override
  String get importanceDashboardLabel => 'Vos notes les plus prioritaires';

  @override
  String get createpininformation =>
      'Votre PIN est requis pour déchiffrer les notes et protéger l\'accès à votre coffre.';

  @override
  String get erroremptypinvalidation => 'Le PIN ne peut pas être vide.';

  @override
  String get errorcharspinvalidation =>
      'Le PIN doit contenir au moins 7 caractères.';

  @override
  String get encryption => 'Chiffrement';

  @override
  String get createcotton => 'Créer';

  @override
  String get decryptionschedulenonactive => 'Planification du déchiffrement';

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

    return 'Planification du déchiffrement le $weekString, $dayString $monthString $yearString $hmsString';
  }

  @override
  String get importancelevel => 'Niveau de priorité';

  @override
  String get encrytionbutton => 'Chiffrer la note';

  @override
  String get encryptionsuccessful => 'Note chiffrée avec succès.';

  @override
  String get encryptionfailed =>
      'Impossible de chiffrer la note. Veuillez vous reconnecter.';

  @override
  String get encryptioncollectionitemdeleteconfirmationtitle =>
      'Supprimer cette note ?';

  @override
  String get encryptioncollectionitemdeletionaccepted => 'Supprimer';

  @override
  String get emptycollection => 'Aucune note chiffrée pour l\'instant.';

  @override
  String get encryptioncollectionitemdeletiondeclined => 'Annuler';

  @override
  String get encryptioncollectionitemlatestdecryptiontitle =>
      'Dernier déchiffrement';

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
  String get recycleitemdeletedtitle => 'Supprimée le';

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
  String get recycledestroytooltip => 'Supprimer définitivement';

  @override
  String get recyclerestoretooltip => 'Restaurer';

  @override
  String get emptyrecycle => 'La corbeille est vide.';

  @override
  String get profile => 'Profil';

  @override
  String get yours => 'Vos informations';

  @override
  String get usernameprofile => 'Nom d\'utilisateur';

  @override
  String get firstnameprofile => 'Prénom';

  @override
  String get lastnameprofile => 'Nom';

  @override
  String get preferences => 'Préférences';

  @override
  String get algorithmpreferenceslabel => 'Algorithme';

  @override
  String algoritmpreferences(String algorithm) {
    return '$algorithm';
  }

  @override
  String get secretkeypreferenceslabel => 'Clé secrète';

  @override
  String secretkeypreferences(String secretkey) {
    return '$secretkey';
  }

  @override
  String get thememodepreferenceslabel => 'Thème';

  @override
  String thememodepreferences(String thememode) {
    return '$thememode';
  }

  @override
  String get modifyprofilepopmenu => 'Modifier le profil';

  @override
  String get changeencryptorpopmenu => 'Modifier les paramètres de chiffrement';

  @override
  String get aboutpopmenu => 'À propos';

  @override
  String get logoutpopmenu => 'Se déconnecter';

  @override
  String get modifyprofiletitle => 'Modifier le profil';

  @override
  String get newusername => 'Nouveau nom d\'utilisateur';

  @override
  String get newfirstname => 'Nouveau prénom';

  @override
  String get newlastname => 'Nouveau nom';

  @override
  String get modifyusernameinformation =>
      'Ne changez votre nom d\'utilisateur que si nécessaire. Vous l\'utiliserez pour vous connecter.';

  @override
  String get modifyencryptortitle => 'Paramètres de chiffrement';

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
      'Pour une sécurité renforcée, générez une nouvelle clé secrète.';

  @override
  String get logoutconfirmation => 'Se déconnecter de Cotton ?';

  @override
  String get logoutconfirmationaccepted => 'Se déconnecter';

  @override
  String get logoutconfirmationdeclined => 'Annuler';

  @override
  String get nearestdecryption => 'Prochain déverrouillage';

  @override
  String get nearestdecryptionhoursremaining => 'Temps restant';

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

    return 'le $weekString, $dString $MMMString $yyyString';
  }

  @override
  String get latestdecyption => 'Dernier déchiffrement';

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
    return 'codecrypt $code';
  }

  @override
  String get vaultOverview => 'Aperçu du coffre';

  @override
  String get recentActivity => 'Activité récente';

  @override
  String get needsAttention => 'Nécessite votre attention';

  @override
  String get greetingMorning => 'Bonjour';

  @override
  String get greetingAfternoon => 'Bon après-midi';

  @override
  String get greetingEvening => 'Bonsoir';

  @override
  String get greetingNight => 'Bonne nuit';

  @override
  String greetingMorningName(String name) {
    return 'Bonjour, $name';
  }

  @override
  String greetingAfternoonName(String name) {
    return 'Bon après-midi, $name';
  }

  @override
  String greetingEveningName(String name) {
    return 'Bonsoir, $name';
  }

  @override
  String greetingNightName(String name) {
    return 'Bonne nuit, $name';
  }

  @override
  String get vaultReadySubtitle => 'Votre coffre est prêt.';

  @override
  String get vaultSetupSubtitle => 'Configurez votre code PIN pour commencer.';

  @override
  String get protectVaultTitle => 'Protégez votre coffre';

  @override
  String get protectVaultMessage =>
      'Créez un code PIN de déchiffrement avant d\'ouvrir des notes chiffrées. Vos notes restent verrouillées jusque-là.';

  @override
  String get vaultProtectedTitle => 'Coffre protégé';

  @override
  String get vaultProtectedMessage =>
      'Votre code PIN de déchiffrement est défini. Les notes chiffrées ne peuvent être ouvertes qu\'avec celui-ci.';

  @override
  String get statTotalNotes => 'Total des notes';

  @override
  String get statTotalNotesDesc => 'Notes chiffrées dans votre coffre';

  @override
  String get statScheduled => 'Planifiées';

  @override
  String get statScheduledDesc => 'En attente de l\'heure de déverrouillage';

  @override
  String get statRecycleBin => 'Dans la corbeille';

  @override
  String get statRecycleBinDesc => 'Notes supprimées que vous pouvez restaurer';

  @override
  String get statImportant => 'Importantes';

  @override
  String get statImportantDesc => 'Marquées comme priorité élevée';

  @override
  String get lastUnlocked => 'Dernier déverrouillage';

  @override
  String get unlockedBadge => 'Déverrouillée';

  @override
  String get noActivityYet => 'Aucune activité pour l\'instant';

  @override
  String get noActivityYetDesc =>
      'Lorsque vous déchiffrez une note, le dernier déverrouillage apparaîtra ici.';

  @override
  String noteIdLabel(String id) {
    return 'ID de note $id';
  }

  @override
  String get vaultEmptyTitle => 'Votre coffre est vide';

  @override
  String get vaultEmptyMessage =>
      'Créez votre première note chiffrée. Elle sera protégée et lisible uniquement avec votre code PIN.';

  @override
  String get dashboardLoadErrorTitle =>
      'Impossible de charger l\'aperçu du coffre';

  @override
  String get retry => 'Réessayer';

  @override
  String get nextUnlock => 'Prochain déverrouillage';

  @override
  String get unlocksIn => 'Déverrouillage dans';

  @override
  String unlockWindowOpens(String date, String time) {
    return 'La fenêtre de déverrouillage s\'ouvre le $date à $time.';
  }

  @override
  String unlockWindowOpened(String date, String time) {
    return 'La fenêtre de déverrouillage s\'est ouverte le $date à $time.';
  }

  @override
  String get fiveMinuteWarning =>
      'Vous aurez 5 minutes pour déchiffrer avant que la note ne soit définitivement effacée.';

  @override
  String get decryptBeforeErased => 'Déchiffrez avant l\'effacement';

  @override
  String get autoErasesIn => 'Effacement automatique dans';

  @override
  String get decryptNow => 'Déchiffrer maintenant';

  @override
  String get scheduledBadge => 'Planifiée';

  @override
  String get readyNowBadge => 'Prête maintenant';

  @override
  String get readyNowBody =>
      'Cette note est disponible maintenant. À la fin du minuteur, elle sera définitivement effacée.';

  @override
  String get scheduledReadySnack =>
      'Une note planifiée est prête. Vous avez 5 minutes pour la déchiffrer.';

  @override
  String get scheduledErasedSnack =>
      'Note planifiée effacée. La fenêtre de déverrouillage est terminée.';

  @override
  String get nearestLoadErrorTitle => 'Impossible de charger la note planifiée';

  @override
  String get nearestLoadErrorMessage => 'Vérifiez puis réessayez.';

  @override
  String get navHome => 'Accueil';

  @override
  String get navVault => 'Coffre';

  @override
  String get navProfile => 'Profil';

  @override
  String get loginWelcomeBack => 'Bon retour';

  @override
  String get loginSubtitle =>
      'Connectez-vous avec votre e-mail pour ouvrir vos notes chiffrées.';

  @override
  String get loginPasswordHint => 'Entrez votre mot de passe';

  @override
  String get loginErrorInvalid =>
      'E-mail ou mot de passe incorrect. Vérifiez les deux et réessayez.';

  @override
  String get loginErrorGeneric => 'Une erreur s\'est produite. Réessayez.';

  @override
  String get loginErrorTitle => 'Connexion impossible';

  @override
  String get loginErrorServer =>
      'Le serveur ne peut pas vous connecter pour le moment. Réessayez dans quelques minutes.';

  @override
  String get loginErrorDisabled =>
      'Ce compte a été désactivé. Contactez les responsables de ce service.';

  @override
  String get loginErrorSession =>
      'Cet appareil n\'a pas pu enregistrer votre session. Autorisez le stockage de données, puis réessayez.';

  @override
  String get loginAccountReadyTitle => 'Votre compte est prêt';

  @override
  String get loginAccountReadyMessage =>
      'Connectez-vous pour ouvrir vos notes.';

  @override
  String get registerLocalTitle => 'Créez votre compte';

  @override
  String get registerLocalSubtitle =>
      'Nous vous enverrons un code à 6 chiffres par e-mail pour confirmer votre adresse.';

  @override
  String get registerHaveAccount => 'Déjà un compte ? Connectez-vous';

  @override
  String get registerPasswordHint => 'Créez un mot de passe';

  @override
  String get registerPasswordHelper =>
      'Au moins 8 caractères. Utilisez quelque chose dont vous vous souviendrez.';

  @override
  String get emailLabel => 'E-mail';

  @override
  String get emailHint => 'nom@exemple.com';

  @override
  String get emailHelper =>
      'Il vous servira à vous connecter sur tous vos appareils.';

  @override
  String get emailEmptyValidation => 'L\'e-mail ne peut pas être vide.';

  @override
  String get emailInvalidValidation =>
      'Saisissez une adresse e-mail valide, par exemple nom@exemple.com.';

  @override
  String get registerErrorEmailTaken =>
      'Cet e-mail est déjà enregistré. Connectez-vous.';

  @override
  String get registerErrorRejected =>
      'Le serveur n\'a pas accepté cette inscription. Réessayez plus tard.';

  @override
  String get verifyEmailTitle => 'Vérifiez votre messagerie';

  @override
  String verifyEmailSubtitle(String email) {
    return 'Nous avons envoyé un code à 6 chiffres à $email. Saisissez-le pour terminer la création de votre compte.';
  }

  @override
  String get verifyCodeLabel => 'Code de vérification';

  @override
  String get verifyCodeHelper =>
      'Gardez cette page ouverte. E-mail introuvable ? Regardez dans vos courriers indésirables.';

  @override
  String get verifyCodeIncomplete => 'Saisissez le code à 6 chiffres.';

  @override
  String get verifyButton => 'Vérifier l\'e-mail';

  @override
  String get verifyResend => 'Envoyer un nouveau code';

  @override
  String verifyResendIn(int seconds) {
    return 'Envoyer un nouveau code dans $seconds s';
  }

  @override
  String get verifyChangeEmail => 'Mauvaise adresse ? Modifiez votre e-mail';

  @override
  String get verifyErrorTitle => 'Pas encore vérifié';

  @override
  String get verifyErrorInvalid =>
      'Ce code est incorrect. Vérifiez-le et réessayez.';

  @override
  String get verifyErrorExpired =>
      'Ce code ne fonctionne plus. Demandez-en un nouveau.';

  @override
  String get verifyErrorRestart =>
      'Cette inscription a expiré. Revenez en arrière et recommencez.';

  @override
  String get verifyErrorTooSoon =>
      'Un code a été envoyé récemment. Consultez vos e-mails ou réessayez plus tard.';

  @override
  String get verifyErrorNotSent =>
      'Impossible d\'envoyer l\'e-mail pour le moment. Réessayez plus tard.';

  @override
  String get verifyErrorOffline =>
      'Impossible de joindre le serveur. Vérifiez votre connexion et réessayez.';

  @override
  String get registerErrorGeneric => 'Compte non créé';

  @override
  String get createPinTitle => 'Créer un code PIN';

  @override
  String get createPinHeadline => 'Protégez votre coffre';

  @override
  String get createPinBody =>
      'Créez un code PIN à 7 chiffres pour déverrouiller vos notes chiffrées.';

  @override
  String get createPinLabel => 'Code PIN à 7 chiffres';

  @override
  String get createPinHelper =>
      'Choisissez un code PIN dont vous vous souviendrez.';

  @override
  String get createPinWarning =>
      'Ce code PIN fonctionne aussi sur vos autres appareils. Il est chiffré avant sa synchronisation. Gardez-le en sécurité.';

  @override
  String get savePin => 'Enregistrer le code PIN';

  @override
  String get pinSaved => 'Code PIN enregistré.';

  @override
  String get pinSaveError =>
      'Impossible d\'enregistrer le code PIN. Réessayez.';

  @override
  String get enterPinTitle => 'Entrer le code PIN';

  @override
  String get enterPinBody =>
      'Entrez votre code PIN à 7 chiffres pour déverrouiller cette note chiffrée.';

  @override
  String get noPinTitle => 'Aucun code PIN';

  @override
  String get noPinBody =>
      'Créez d\'abord un code PIN pour protéger et déverrouiller vos notes.';

  @override
  String get wrongPin => 'Code PIN incorrect. Réessayez.';

  @override
  String get cancel => 'Annuler';

  @override
  String get close => 'Fermer';

  @override
  String get trustLocalEncrypted => 'Chiffré et stocké sur cet appareil.';

  @override
  String get trustEncryptedSync =>
      'Vos notes sont chiffrées avant leur synchronisation.';

  @override
  String get vaultTitle => 'Coffre';

  @override
  String get newNote => 'Nouvelle note';

  @override
  String get recycleBin => 'Corbeille';

  @override
  String get noteEncrypted => 'Note chiffrée';

  @override
  String get noteIdShort => 'ID de note';

  @override
  String get lastUnlockedLabel => 'Dernier déverrouillage';

  @override
  String get neverUnlocked => 'Jamais déverrouillée';

  @override
  String get algorithmLabel => 'Algorithme';

  @override
  String get priorityLabel => 'Priorité';

  @override
  String get moveToRecycleTitle => 'Déplacer vers la corbeille ?';

  @override
  String get moveToRecycleBody =>
      'Cette note sera déplacée vers la corbeille. Vous pourrez la restaurer plus tard.';

  @override
  String get move => 'Déplacer';

  @override
  String get noteMovedToRecycle => 'Note déplacée vers la corbeille.';

  @override
  String get decryptedNoteTitle => 'Note déverrouillée';

  @override
  String get decryptedNoteBanner =>
      'Cette note a été déverrouillée localement sur votre appareil.';

  @override
  String get noteContent => 'Contenu de la note';

  @override
  String get encryptedOnLabel => 'Chiffrée le';

  @override
  String get closeAction => 'Fermer';

  @override
  String get unlockingNote => 'Déverrouillage...';

  @override
  String get couldNotUnlockNote =>
      'Impossible de déverrouiller cette note. Réessayez.';

  @override
  String get details => 'Détails';

  @override
  String get createEncryptedNoteTitle => 'Créer une note chiffrée';

  @override
  String get createNoteTrust =>
      'Votre note est chiffrée sur cet appareil avant d\'être enregistrée ou synchronisée.';

  @override
  String get secretNoteLabel => 'Note secrète';

  @override
  String get secretNoteHint => 'Écrivez la note que vous souhaitez protéger...';

  @override
  String get secretNoteHelper => '1000 caractères maximum.';

  @override
  String get noteEmptyError => 'La note ne peut pas être vide.';

  @override
  String get scheduleSection => 'Planification du déverrouillage (facultatif)';

  @override
  String get noSchedule => 'Sans planification';

  @override
  String get setUnlockSchedule => 'Définir une planification';

  @override
  String get scheduleHelper =>
      'Si planifiée, cette note ne peut être déverrouillée que pendant la fenêtre définie.';

  @override
  String get pickTime => 'Choisir l\'heure';

  @override
  String get removeSchedule => 'Supprimer la planification';

  @override
  String get scheduleFutureError => 'Choisissez une date future.';

  @override
  String get unlockWindowInfo =>
      'Fenêtre de déverrouillage : 5 dernières minutes avant l\'expiration.';

  @override
  String get reminderToggle => 'Me rappeler';

  @override
  String get reminderHelper =>
      'Rappel local sur cet appareil. Si les notifications OS ne sont pas autorisées, les rappels apparaissent quand l\'application est ouverte.';

  @override
  String get prioritySection => 'Priorité';

  @override
  String get priorityLow => 'Faible';

  @override
  String get priorityNormal => 'Normale';

  @override
  String get priorityHigh => 'Élevée';

  @override
  String get priorityCritical => 'Critique';

  @override
  String get encryptAndSave => 'Chiffrer et enregistrer';

  @override
  String get encrypting => 'Chiffrement...';

  @override
  String get noteEncryptedSuccess => 'Note chiffrée avec succès.';

  @override
  String get noteEncryptFailed => 'Impossible de chiffrer la note. Réessayez.';

  @override
  String get sessionNotActive => 'Session inactive. Veuillez vous reconnecter.';

  @override
  String get scheduleSoonTitle => 'Planification très proche';

  @override
  String get scheduleSoonBody =>
      'Cette planification est dans moins de 5 minutes. La note peut devenir prête bientôt et expirer rapidement. Continuer ?';

  @override
  String get continueAction => 'Continuer';

  @override
  String get recycleBinTitle => 'Corbeille';

  @override
  String get recycleInfo =>
      'Les notes ici peuvent être restaurées jusqu\'à leur suppression définitive.';

  @override
  String get recycleEmptyTitle => 'La corbeille est vide';

  @override
  String get recycleEmptyBody =>
      'Les notes déplacées ici peuvent être restaurées ou supprimées définitivement.';

  @override
  String get deletedOn => 'Supprimée le';

  @override
  String get restore => 'Restaurer';

  @override
  String get deleteForever => 'Supprimer définitivement';

  @override
  String get restoreSuccess => 'Note restaurée.';

  @override
  String get deleteForeverTitle => 'Supprimer définitivement cette note ?';

  @override
  String get deleteForeverBody =>
      'Cette action est irréversible. La note sera supprimée de tous vos appareils.';

  @override
  String get deletedForeverSuccess => 'Note supprimée définitivement.';

  @override
  String get profileTitle => 'Profil';

  @override
  String get accountSection => 'Compte';

  @override
  String get securitySection => 'Sécurité';

  @override
  String get appSection => 'Application';

  @override
  String get nameLabel => 'Nom';

  @override
  String get notSet => 'Non défini';

  @override
  String get pinStatusLabel => 'Code PIN du coffre';

  @override
  String get pinActive => 'Actif';

  @override
  String get pinNotSet => 'Non défini';

  @override
  String get themeLabel => 'Thème';

  @override
  String get themeLight => 'Clair';

  @override
  String get themeDark => 'Sombre';

  @override
  String get themeSystem => 'Système';

  @override
  String get aboutCotton => 'À propos de Cotton';

  @override
  String get signOut => 'Se déconnecter';

  @override
  String get editProfile => 'Modifier le profil';

  @override
  String get saveChanges => 'Enregistrer';

  @override
  String get profileUpdated => 'Profil mis à jour.';

  @override
  String get profileUpdateFailed => 'Impossible de mettre à jour le profil.';

  @override
  String get firstNameLabel => 'Prénom';

  @override
  String get lastNameLabel => 'Nom de famille';

  @override
  String get optional => 'Facultatif';

  @override
  String get usernameHelper => 'Utilisez un nom que vous reconnaîtrez.';

  @override
  String get nameValidation =>
      'Le nom ne peut pas contenir de caractères spéciaux.';

  @override
  String get usernameMinValidation =>
      'Le nom d\'utilisateur doit contenir au moins 3 caractères.';

  @override
  String get encryptionSettingsTitle => 'Paramètres de chiffrement';

  @override
  String get sensitiveSettings => 'Paramètres sensibles';

  @override
  String get sensitiveKeyWarning =>
      'L\'algorithme s\'applique aux nouvelles notes. Vos notes existantes gardent le leur et restent lisibles.';

  @override
  String get algorithmHelper =>
      'Algorithme utilisé pour chiffrer les nouvelles notes.';

  @override
  String get encryptionKeyLabel => 'Clé de chiffrement';

  @override
  String get keyHiddenSafety => 'Masquée pour votre sécurité';

  @override
  String get reveal => 'Afficher';

  @override
  String get hide => 'Masquer';

  @override
  String get generateNewKey => 'Générer une nouvelle clé';

  @override
  String get generateKeyTitle => 'Générer une nouvelle clé de chiffrement ?';

  @override
  String get generateKeyBody =>
      'Toutes vos notes sur cet appareil seront verrouillées avec la nouvelle clé. Elles restent lisibles comme avant.';

  @override
  String get newKeyGenerated => 'Nouvelle clé de chiffrement générée.';

  @override
  String get keyGenerateFailed => 'Impossible de générer la clé.';

  @override
  String get scheduledNotesTitle => 'Notes planifiées';

  @override
  String get noScheduledNotes => 'Aucune note planifiée';

  @override
  String get noScheduledNotesBody =>
      'Les notes avec une planification apparaîtront ici.';

  @override
  String get logoutTitle => 'Se déconnecter de Cotton ?';

  @override
  String get logoutBody =>
      'Vous pourrez vous reconnecter à tout moment. Vos notes chiffrées restent sur cet appareil.';

  @override
  String get lockedBadge => 'Verrouillée';

  @override
  String profileSemantics(String name) {
    return 'Profil : $name';
  }

  @override
  String get changeProfilePhoto => 'Changer la photo de profil';

  @override
  String get takePhoto => 'Prendre une photo';

  @override
  String get chooseFromGallery => 'Choisir dans la galerie';

  @override
  String get chooseFile => 'Choisir un fichier';

  @override
  String get choosePreset => 'Choisir un avatar';

  @override
  String get resetAvatar => 'Réinitialiser par défaut';

  @override
  String get avatarPreviewTitle => 'Aperçu';

  @override
  String get avatarPreviewHint => 'Voici à quoi ressemblera votre avatar.';

  @override
  String get saveAvatar => 'Enregistrer';

  @override
  String get avatarUpdated => 'Photo de profil mise à jour.';

  @override
  String get avatarReset => 'Photo de profil réinitialisée.';

  @override
  String get avatarPickFailed =>
      'Impossible d\'ouvrir le sélecteur d\'images. Réessayez.';

  @override
  String get avatarUpdateFailed =>
      'Impossible de mettre à jour la photo de profil. Réessayez.';

  @override
  String get avatarErrorPermission =>
      'Accès refusé. Autorisez l\'accès aux photos dans vos réglages pour continuer.';

  @override
  String get avatarErrorUnsupported =>
      'Ce type de fichier n\'est pas pris en charge. Choisissez une image JPG, PNG ou WebP.';

  @override
  String get avatarErrorTooLarge =>
      'Cette image est trop grande. Choisissez-en une plus petite.';

  @override
  String avatarPresetSemantics(int index) {
    return 'Avatar prédéfini $index';
  }

  @override
  String get syncSection => 'Synchronisation';

  @override
  String get syncIdleTitle => 'Synchronisation automatique';

  @override
  String get syncIdleMessage =>
      'Elle se lance d\'elle-même quand c\'est possible. Vous pouvez aussi synchroniser maintenant.';

  @override
  String get syncRunningTitle => 'Synchronisation…';

  @override
  String get syncRunningMessage =>
      'Vous pouvez continuer à utiliser l\'application.';

  @override
  String get syncDoneTitle => 'Synchronisation terminée';

  @override
  String get syncDoneConflictsTitle => 'Synchronisé avec des conflits';

  @override
  String syncCounts(int pushed, int pulled) {
    return 'Envoyées : $pushed · Reçues : $pulled';
  }

  @override
  String get syncNoChanges => 'Rien n\'a été envoyé ni reçu.';

  @override
  String syncConflicts(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count notes en conflit n\'ont pas été envoyées.',
      one: '1 note en conflit n\'a pas été envoyée.',
    );
    return '$_temp0';
  }

  @override
  String get syncSkippedTitle => 'Rien n\'a été synchronisé';

  @override
  String get syncSkippedMessage =>
      'Une autre synchronisation était déjà en cours. Réessayez dans un instant.';

  @override
  String get syncSignedOutTitle => 'Non connecté à la synchronisation';

  @override
  String get syncSignedOutMessage =>
      'Reconnectez-vous en ligne pour commencer la synchronisation. D\'ici là, vos notes restent uniquement sur cet appareil.';

  @override
  String get syncSessionTitle => 'Connexion au service impossible';

  @override
  String get syncSessionMessage =>
      'Vérifiez votre connexion et réessayez. Si cela se reproduit, reconnectez-vous.';

  @override
  String get syncKeyTitle => 'Reconnectez-vous pour synchroniser';

  @override
  String get syncKeyMessage =>
      'La clé qui protège vos notes synchronisées n\'est pas déverrouillée sur cet appareil. Une nouvelle connexion la déverrouille.';

  @override
  String get syncFailedTitle => 'Échec de la synchronisation';

  @override
  String get syncFailedMessage =>
      'Vos notes sont toujours sur cet appareil. Vérifiez votre connexion et réessayez.';

  @override
  String get syncNow => 'Synchroniser';

  @override
  String get syncTryAgain => 'Réessayer';

  @override
  String get syncSignIn => 'Se reconnecter';

  @override
  String get syncSignInDialogTitle => 'Se reconnecter ?';

  @override
  String get syncSignInDialogMessage =>
      'Vous serez déconnecté et redirigé vers l\'écran de connexion. Vos notes chiffrées restent sur cet appareil.';

  @override
  String get syncNowTooltip =>
      'Envoyer vos modifications et recevoir les nouvelles';

  @override
  String get syncPrivacy =>
      'Seules des données chiffrées sont synchronisées. Votre clé secrète n\'est jamais envoyée sans être chiffrée.';

  @override
  String get couldNotUnlockNoteBody => 'Revenez en arrière et réessayez.';

  @override
  String get noteKeyMissingBody =>
      'La clé de cette note n\'est plus sur cet appareil. Si la note a été synchronisée, elle reviendra à la prochaine synchronisation.';

  @override
  String get signInEmailHelper =>
      'Vous vous connectez avec cet e-mail. Il ne peut pas être modifié ici.';

  @override
  String get keyDontShare =>
      'Cette clé verrouille vos notes sur cet appareil. Elle reste dans le stockage sécurisé : Afficher ne montre que son empreinte.';

  @override
  String get exactReminderTitle => 'Recevoir les rappels à l\'heure ?';

  @override
  String get exactReminderBody =>
      'Android peut afficher les rappels en retard, après la fin de la fenêtre de déverrouillage de 5 minutes. Autorisez les alarmes et rappels pour Cotton afin de les recevoir à l\'heure.';

  @override
  String get notNow => 'Plus tard';

  @override
  String get openSettings => 'Ouvrir les réglages';

  @override
  String get reminderSoonTitle => 'Note planifiée';

  @override
  String get reminderSoonBody =>
      'Une note planifiée sera prête à être déchiffrée dans 10 minutes.';

  @override
  String get reminderReadyTitle => 'Note planifiée prête';

  @override
  String reminderReadyBody(String time) {
    return 'Ouvrez-la avant $time. Ensuite, elle sera définitivement effacée.';
  }
}
