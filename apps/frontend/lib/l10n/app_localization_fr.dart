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
  String get spontanious => 'Vos notes, chiffr?es et priv?es.';

  @override
  String get signin => 'Connectez-vous ? votre coffre';

  @override
  String get username => 'Nom d\'utilisateur';

  @override
  String get password => 'Mot de passe';

  @override
  String get loginbutton => 'Se connecter';

  @override
  String get createaccount => 'Cr?er un compte';

  @override
  String get policy => 'Politique de confidentialit? 2026';

  @override
  String get applicationName => 'Cotton';

  @override
  String get applicationVersion => '1.0.0';

  @override
  String get applicationLegalese => '? 2026 Cotton. Tous droits r?serv?s.';

  @override
  String get errorPasswordValidation =>
      'Le mot de passe doit contenir au moins 8 caract?res.';

  @override
  String get authenticationsuccessful => 'Connexion réussie.';

  @override
  String get authenticationExceptionMessage =>
      '?chec de la connexion. V?rifiez votre nom d\'utilisateur et votre mot de passe.';

  @override
  String get register => 'Cr?ez votre compte';

  @override
  String get registerheadline => 'Commencez ? prot?ger vos notes';

  @override
  String get registertitle =>
      'Gardez des notes priv?es que vous seul pouvez d?verrouiller.';

  @override
  String get registerbutton => 'Créer un compte';

  @override
  String get emptyUsernameValidation =>
      'Le nom d\'utilisateur ne peut pas ?tre vide.';

  @override
  String get charUsernameValidation =>
      'Le nom d\'utilisateur doit contenir au moins 5 caract?res.';

  @override
  String get emptyPasswordValidation =>
      'Le mot de passe ne peut pas être vide.';

  @override
  String get charPasswordValidation =>
      'Le mot de passe doit contenir au moins 8 caractères.';

  @override
  String get registerNow => 'Pas de compte ? Inscrivez-vous';

  @override
  String get registersuccessful => 'Compte cr?? avec succ?s.';

  @override
  String get registerfailed =>
      'Impossible de cr?er le compte. Veuillez r?essayer.';

  @override
  String get setuppindecryption => 'Configurez votre code PIN de d?chiffrement';

  @override
  String get createpinbutton => 'Cr?er le PIN';

  @override
  String get pincreatesuccessful => 'PIN cr?? avec succ?s.';

  @override
  String get pincreatedfailed =>
      'Impossible de cr?er le PIN. Veuillez vous reconnecter.';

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
  String get totalDashboardLabel => 'Notes chiffr?es cr??es dans ce compte';

  @override
  String get waitingDashboardTitle => 'Planifi?es';

  @override
  String get waitingDashboardLabel =>
      'Notes en attente de d?verrouillage ? l\'heure pr?vue';

  @override
  String get deletedDashboardTitle => 'Supprim?es';

  @override
  String get deletedDashboardLabel => 'Notes que vous pouvez encore restaurer';

  @override
  String get importanceDashboardTitle => 'Importantes';

  @override
  String get importanceDashboardLabel => 'Vos notes les plus prioritaires';

  @override
  String get createpininformation =>
      'Votre PIN est requis pour d?chiffrer les notes et prot?ger l\'acc?s ? votre coffre.';

  @override
  String get erroremptypinvalidation => 'Le PIN ne peut pas ?tre vide.';

  @override
  String get errorcharspinvalidation =>
      'Le PIN doit contenir au moins 7 caract?res.';

  @override
  String get encryption => 'Chiffrement';

  @override
  String get createcotton => 'Cr?er';

  @override
  String get decryptionschedulenonactive => 'Planification du d?chiffrement';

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
  String get importancelevel => 'Niveau de priorit?';

  @override
  String get encrytionbutton => 'Chiffrer la note';

  @override
  String get encryptionsuccessful => 'Note chiffr?e avec succ?s.';

  @override
  String get encryptionfailed =>
      'Impossible de chiffrer la note. Veuillez vous reconnecter.';

  @override
  String get encryptioncollectionitemdeleteconfirmationtitle =>
      'Supprimer cette note ?';

  @override
  String get encryptioncollectionitemdeletionaccepted => 'Supprimer';

  @override
  String get emptycollection => 'Aucune note chiffr?e pour l\'instant.';

  @override
  String get encryptioncollectionitemdeletiondeclined => 'Annuler';

  @override
  String get encryptioncollectionitemlatestdecryptiontitle =>
      'Dernier d?chiffrement';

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
  String get recycleitemdeletedtitle => 'Supprim?e le';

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
  String get recycledestroytooltip => 'Supprimer d?finitivement';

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
  String get firstnameprofile => 'Pr?nom';

  @override
  String get lastnameprofile => 'Nom';

  @override
  String get preferences => 'Pr?f?rences';

  @override
  String get algorithmpreferenceslabel => 'Algorithme';

  @override
  String algoritmpreferences(String algorithm) {
    return '$algorithm';
  }

  @override
  String get secretkeypreferenceslabel => 'Cl? secr?te';

  @override
  String secretkeypreferences(String secretkey) {
    return '$secretkey';
  }

  @override
  String get thememodepreferenceslabel => 'Th?me';

  @override
  String thememodepreferences(String thememode) {
    return '$thememode';
  }

  @override
  String get modifyprofilepopmenu => 'Modifier le profil';

  @override
  String get changeencryptorpopmenu => 'Modifier les param?tres de chiffrement';

  @override
  String get aboutpopmenu => '? propos';

  @override
  String get logoutpopmenu => 'Se d?connecter';

  @override
  String get modifyprofiletitle => 'Modifier le profil';

  @override
  String get newusername => 'Nouveau nom d\'utilisateur';

  @override
  String get newfirstname => 'Nouveau pr?nom';

  @override
  String get newlastname => 'Nouveau nom';

  @override
  String get modifyusernameinformation =>
      'Ne changez votre nom d\'utilisateur que si n?cessaire. Vous l\'utiliserez pour vous connecter.';

  @override
  String get modifyencryptortitle => 'Param?tres de chiffrement';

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
      'Pour une s?curit? renforc?e, g?n?rez une nouvelle cl? secr?te.';

  @override
  String get logoutconfirmation => 'Se d?connecter de Cotton ?';

  @override
  String get logoutconfirmationaccepted => 'Se d?connecter';

  @override
  String get logoutconfirmationdeclined => 'Annuler';

  @override
  String get nearestdecryption => 'Prochain d?verrouillage';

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
  String get latestdecyption => 'Dernier d?chiffrement';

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
  String get vaultOverview => 'Aper?u du coffre';

  @override
  String get recentActivity => 'Activit? r?cente';

  @override
  String get needsAttention => 'N?cessite votre attention';

  @override
  String get greetingMorning => 'Bonjour';

  @override
  String get greetingAfternoon => 'Bon apr?s-midi';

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
    return 'Bon apr?s-midi, $name';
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
  String get vaultReadySubtitle => 'Votre coffre est pr?t.';

  @override
  String get vaultSetupSubtitle => 'Configurez votre code PIN pour commencer.';

  @override
  String get protectVaultTitle => 'Prot?gez votre coffre';

  @override
  String get protectVaultMessage =>
      'Cr?ez un code PIN de d?chiffrement avant d\'ouvrir des notes chiffr?es. Vos notes restent verrouill?es jusque-l?.';

  @override
  String get vaultProtectedTitle => 'Coffre prot?g?';

  @override
  String get vaultProtectedMessage =>
      'Votre code PIN de d?chiffrement est d?fini. Les notes chiffr?es ne peuvent ?tre ouvertes qu\'avec celui-ci.';

  @override
  String get statTotalNotes => 'Total des notes';

  @override
  String get statTotalNotesDesc => 'Notes chiffr?es dans votre coffre';

  @override
  String get statScheduled => 'Planifi?es';

  @override
  String get statScheduledDesc => 'En attente de l\'heure de d?verrouillage';

  @override
  String get statRecycleBin => 'Dans la corbeille';

  @override
  String get statRecycleBinDesc => 'Notes supprim?es que vous pouvez restaurer';

  @override
  String get statImportant => 'Importantes';

  @override
  String get statImportantDesc => 'Marqu?es comme priorit? ?lev?e';

  @override
  String get lastUnlocked => 'Dernier d?verrouillage';

  @override
  String get unlockedBadge => 'D?verrouill?e';

  @override
  String get noActivityYet => 'Aucune activit? pour l\'instant';

  @override
  String get noActivityYetDesc =>
      'Lorsque vous d?chiffrez une note, le dernier d?verrouillage appara?tra ici.';

  @override
  String noteIdLabel(String id) {
    return 'ID de note $id';
  }

  @override
  String get vaultEmptyTitle => 'Votre coffre est vide';

  @override
  String get vaultEmptyMessage =>
      'Cr?ez votre premi?re note chiffr?e. Elle sera prot?g?e et lisible uniquement avec votre code PIN.';

  @override
  String get dashboardLoadErrorTitle =>
      'Impossible de charger l\'aper?u du coffre';

  @override
  String get retry => 'R?essayer';

  @override
  String get nextUnlock => 'Prochain d?verrouillage';

  @override
  String get unlocksIn => 'D?verrouillage dans';

  @override
  String unlockWindowOpens(String date, String time) {
    return 'La fen?tre de d?verrouillage s\'ouvre le $date ? $time.';
  }

  @override
  String unlockWindowOpened(String date, String time) {
    return 'La fen?tre de d?verrouillage s\'est ouverte le $date ? $time.';
  }

  @override
  String get fiveMinuteWarning =>
      'Vous aurez 5 minutes pour d?chiffrer avant que la note ne soit d?finitivement effac?e.';

  @override
  String get decryptBeforeErased => 'D?chiffrez avant l\'effacement';

  @override
  String get autoErasesIn => 'Effacement automatique dans';

  @override
  String get decryptNow => 'D?chiffrer maintenant';

  @override
  String get scheduledBadge => 'Planifi?e';

  @override
  String get readyNowBadge => 'Pr?te maintenant';

  @override
  String get readyNowBody =>
      'Cette note est disponible maintenant. ? la fin du minuteur, elle sera d?finitivement effac?e.';

  @override
  String get scheduledReadySnack =>
      'Une note planifi?e est pr?te. Vous avez 5 minutes pour la d?chiffrer.';

  @override
  String get scheduledErasedSnack =>
      'Note planifi?e effac?e. La fen?tre de d?verrouillage est termin?e.';

  @override
  String get nearestLoadErrorTitle => 'Impossible de charger la note planifi?e';

  @override
  String get nearestLoadErrorMessage => 'V?rifiez puis r?essayez.';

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
  String get createPinTitle => 'Cr?er un code PIN';

  @override
  String get createPinHeadline => 'Prot?gez votre coffre';

  @override
  String get createPinBody =>
      'Cr?ez un code PIN ? 7 chiffres pour d?verrouiller les notes chiffr?es sur cet appareil.';

  @override
  String get createPinLabel => 'Code PIN ? 7 chiffres';

  @override
  String get createPinHelper =>
      'Choisissez un code PIN dont vous vous souviendrez.';

  @override
  String get createPinWarning =>
      'Ce code PIN est utilis? uniquement sur cet appareil. Gardez-le en s?curit?.';

  @override
  String get savePin => 'Enregistrer le code PIN';

  @override
  String get pinSaved => 'Code PIN enregistr?.';

  @override
  String get pinSaveError =>
      'Impossible d\'enregistrer le code PIN. R?essayez.';

  @override
  String get enterPinTitle => 'Entrer le code PIN';

  @override
  String get enterPinBody =>
      'Entrez votre code PIN ? 7 chiffres pour d?verrouiller cette note chiffr?e.';

  @override
  String get noPinTitle => 'Aucun code PIN';

  @override
  String get noPinBody =>
      'Cr?ez d\'abord un code PIN pour prot?ger et d?verrouiller vos notes.';

  @override
  String get wrongPin => 'Code PIN incorrect. R?essayez.';

  @override
  String get cancel => 'Annuler';

  @override
  String get close => 'Fermer';

  @override
  String get trustLocalEncrypted => 'Chiffr? et stock? sur cet appareil.';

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
  String get noteEncrypted => 'Note chiffr?e';

  @override
  String get noteIdShort => 'ID de note';

  @override
  String get lastUnlockedLabel => 'Dernier d?verrouillage';

  @override
  String get neverUnlocked => 'Jamais d?verrouill?e';

  @override
  String get algorithmLabel => 'Algorithme';

  @override
  String get priorityLabel => 'Priorit?';

  @override
  String get moveToRecycleTitle => 'D?placer vers la corbeille ?';

  @override
  String get moveToRecycleBody =>
      'Cette note sera d?plac?e vers la corbeille. Vous pourrez la restaurer plus tard.';

  @override
  String get move => 'D?placer';

  @override
  String get noteMovedToRecycle => 'Note d?plac?e vers la corbeille.';

  @override
  String get decryptedNoteTitle => 'Note d?verrouill?e';

  @override
  String get decryptedNoteBanner =>
      'Cette note a ?t? d?verrouill?e localement sur votre appareil.';

  @override
  String get noteContent => 'Contenu de la note';

  @override
  String get encryptedOnLabel => 'Chiffr?e le';

  @override
  String get closeAction => 'Fermer';

  @override
  String get unlockingNote => 'D?verrouillage...';

  @override
  String get couldNotUnlockNote =>
      'Impossible de d?verrouiller cette note. R?essayez.';

  @override
  String get details => 'D?tails';

  @override
  String get createEncryptedNoteTitle => 'Cr?er une note chiffr?e';

  @override
  String get createNoteTrust =>
      'Votre note sera chiffr?e et stock?e uniquement sur cet appareil.';

  @override
  String get secretNoteLabel => 'Note secr?te';

  @override
  String get secretNoteHint => '?crivez la note que vous souhaitez prot?ger...';

  @override
  String get secretNoteHelper => '1000 caract?res maximum.';

  @override
  String get noteEmptyError => 'La note ne peut pas ?tre vide.';

  @override
  String get scheduleSection => 'Planification du d?verrouillage (facultatif)';

  @override
  String get noSchedule => 'Sans planification';

  @override
  String get setUnlockSchedule => 'D?finir une planification';

  @override
  String get scheduleHelper =>
      'Si planifi?e, cette note ne peut ?tre d?verrouill?e que pendant la fen?tre d?finie.';

  @override
  String get pickTime => 'Choisir l\'heure';

  @override
  String get removeSchedule => 'Supprimer la planification';

  @override
  String get scheduleFutureError => 'Choisissez une date future.';

  @override
  String get unlockWindowInfo =>
      'Fen?tre de d?verrouillage : 5 derni?res minutes avant l\'expiration.';

  @override
  String get reminderToggle => 'Me rappeler';

  @override
  String get reminderHelper =>
      'Rappel local sur cet appareil. Si les notifications OS ne sont pas autoris?es, les rappels apparaissent quand l\'application est ouverte.';

  @override
  String get prioritySection => 'Priorit?';

  @override
  String get priorityLow => 'Faible';

  @override
  String get priorityNormal => 'Normale';

  @override
  String get priorityHigh => '?lev?e';

  @override
  String get priorityCritical => 'Critique';

  @override
  String get encryptAndSave => 'Chiffrer et enregistrer';

  @override
  String get encrypting => 'Chiffrement...';

  @override
  String get noteEncryptedSuccess => 'Note chiffr?e avec succ?s.';

  @override
  String get noteEncryptFailed => 'Impossible de chiffrer la note. R?essayez.';

  @override
  String get sessionNotActive => 'Session inactive. Veuillez vous reconnecter.';

  @override
  String get scheduleSoonTitle => 'Planification tr?s proche';

  @override
  String get scheduleSoonBody =>
      'Cette planification est dans moins de 5 minutes. La note peut devenir pr?te bient?t et expirer rapidement. Continuer ?';

  @override
  String get continueAction => 'Continuer';

  @override
  String get recycleBinTitle => 'Corbeille';

  @override
  String get recycleInfo =>
      'Les notes ici restent sur cet appareil jusqu\'? suppression d?finitive.';

  @override
  String get recycleEmptyTitle => 'La corbeille est vide';

  @override
  String get recycleEmptyBody =>
      'Les notes d?plac?es ici peuvent ?tre restaur?es ou supprim?es d?finitivement.';

  @override
  String get deletedOn => 'Supprim?e le';

  @override
  String get restore => 'Restaurer';

  @override
  String get deleteForever => 'Supprimer d?finitivement';

  @override
  String get restoreSuccess => 'Note restaur?e.';

  @override
  String get deleteForeverTitle => 'Supprimer d?finitivement cette note ?';

  @override
  String get deleteForeverBody =>
      'Cette action est irr?versible. La note sera supprim?e de cet appareil.';

  @override
  String get deletedForeverSuccess => 'Note supprim?e d?finitivement.';

  @override
  String get profileTitle => 'Profil';

  @override
  String get accountSection => 'Compte';

  @override
  String get securitySection => 'S?curit?';

  @override
  String get appSection => 'Application';

  @override
  String get nameLabel => 'Nom';

  @override
  String get notSet => 'Non d?fini';

  @override
  String get pinStatusLabel => 'Code PIN du coffre';

  @override
  String get pinActive => 'Actif';

  @override
  String get pinNotSet => 'Non d?fini';

  @override
  String get themeLabel => 'Th?me';

  @override
  String get themeLight => 'Clair';

  @override
  String get themeDark => 'Sombre';

  @override
  String get themeSystem => 'Système';

  @override
  String get aboutCotton => '? propos de Cotton';

  @override
  String get signOut => 'Se d?connecter';

  @override
  String get editProfile => 'Modifier le profil';

  @override
  String get saveChanges => 'Enregistrer';

  @override
  String get profileUpdated => 'Profil mis ? jour.';

  @override
  String get profileUpdateFailed => 'Impossible de mettre ? jour le profil.';

  @override
  String get firstNameLabel => 'Pr?nom';

  @override
  String get lastNameLabel => 'Nom de famille';

  @override
  String get optional => 'Facultatif';

  @override
  String get usernameHelper => 'Utilisez un nom que vous reconna?trez.';

  @override
  String get nameValidation =>
      'Le nom ne peut contenir que des lettres et des espaces.';

  @override
  String get usernameMinValidation =>
      'Le nom d\'utilisateur doit contenir au moins 3 caract?res.';

  @override
  String get encryptionSettingsTitle => 'Param?tres de chiffrement';

  @override
  String get sensitiveSettings => 'Param?tres sensibles';

  @override
  String get sensitiveKeyWarning =>
      'Votre cl? de chiffrement est stock?e localement sur cet appareil. La modifier peut rendre les anciennes notes illisibles.';

  @override
  String get algorithmHelper =>
      'Algorithme utilis? pour chiffrer les nouvelles notes.';

  @override
  String get encryptionKeyLabel => 'Cl? de chiffrement';

  @override
  String get keyHiddenSafety => 'Masqu?e pour votre s?curit?';

  @override
  String get reveal => 'Afficher';

  @override
  String get hide => 'Masquer';

  @override
  String get generateNewKey => 'G?n?rer une nouvelle cl?';

  @override
  String get generateKeyTitle => 'G?n?rer une nouvelle cl? de chiffrement ?';

  @override
  String get generateKeyBody =>
      'Une nouvelle cl? sera stock?e sur cet appareil. Assurez-vous de comprendre l\'impact avant de continuer.';

  @override
  String get newKeyGenerated => 'Nouvelle cl? de chiffrement g?n?r?e.';

  @override
  String get keyGenerateFailed => 'Impossible de g?n?rer la cl?.';

  @override
  String get scheduledNotesTitle => 'Notes planifi?es';

  @override
  String get noScheduledNotes => 'Aucune note planifi?e';

  @override
  String get noScheduledNotesBody =>
      'Les notes avec une planification appara?tront ici.';

  @override
  String get logoutTitle => 'Se d?connecter de Cotton ?';

  @override
  String get logoutBody =>
      'Vous pourrez vous reconnecter ? tout moment. Vos notes chiffr?es restent sur cet appareil.';

  @override
  String get lockedBadge => 'Verrouill?e';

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
      'Une autre synchronisation était déjà en cours, ou cet appareil n\'est pas connecté au service. Réessayez, puis reconnectez-vous si cela se reproduit.';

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
}
