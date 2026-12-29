/// Simple, dependency-free English / Bangla strings.
///
/// Access through `context.s` (see `settings_scope.dart`).
class AppStrings {
  const AppStrings._({
    required this.appName,
    required this.tagline,
    required this.tools,
    required this.toolScan,
    required this.toolScanDesc,
    required this.toolImageToPdf,
    required this.toolImageToPdfDesc,
    required this.toolMerge,
    required this.toolMergeDesc,
    required this.toolSplit,
    required this.toolSplitDesc,
    required this.toolCompress,
    required this.toolCompressDesc,
    required this.toolReorder,
    required this.toolReorderDesc,
    required this.toolNup,
    required this.toolNupDesc,
    required this.toolConvert,
    required this.toolConvertDesc,
    required this.soon,
    required this.comingSoonTitle,
    required this.comingSoonMsg,
    required this.recentFiles,
    required this.seeAll,
    required this.noFilesYet,
    required this.myFiles,
    required this.camera,
    required this.gallery,
    required this.noPagesHint,
    required this.savePdf,
    required this.edit,
    required this.delete,
    required this.rotate,
    required this.rotateLeft,
    required this.rotateRight,
    required this.crop,
    required this.filter,
    required this.done,
    required this.cancel,
    required this.resetCrop,
    required this.filterOriginal,
    required this.filterGray,
    required this.filterBw,
    required this.filterEnhance,
    required this.processing,
    required this.processingOf,
    required this.creatingPdf,
    required this.fileName,
    required this.pageSize,
    required this.sizeA4,
    required this.sizeLetter,
    required this.sizeFit,
    required this.save,
    required this.share,
    required this.open,
    required this.saveToDevice,
    required this.savedToDevice,
    required this.saveFailed,
    required this.discardTitle,
    required this.discardMsg,
    required this.discard,
    required this.keepEditing,
    required this.rename,
    required this.deleteFileTitle,
    required this.deleteFileMsg,
    required this.settings,
    required this.theme,
    required this.themeSystem,
    required this.themeLight,
    required this.themeDark,
    required this.language,
    required this.pdfReady,
    required this.page,
    required this.pagesLabel,
    required this.dragHint,
    required this.noViewerApp,
    required this.cropHint,
    required this.invalidCrop,
    required this.editPage,
    required this.somethingWrong,
    required this.offlineNote,
    required this.nameEmpty,
    required this.couldNotLoadImage,
    required this.backToHome,
    required this.toolBook,
    required this.toolBookDesc,
    required this.autoDetect,
    required this.noDocFound,
    required this.filterBrighten,
    required this.adjust,
    required this.brightness,
    required this.contrast,
    required this.removeHands,
    required this.removeHandsDesc,
    required this.flattenCurves,
    required this.flattenDesc,
    required this.applyToAll,
    required this.appliedToAll,
    required this.autoCrop,
    required this.autoCropDesc,
    required this.splitPages,
    required this.sizeAuto,
    required this.bookHint,
    required this.reset,
    required this.notifOcr,
    required this.ocrModelsTitle,
    required this.importModels,
    required this.importModelsHint,
    required this.modelsReadyLabel,
    required this.startOcr,
    required this.ocrSlowNote,
    required this.resume,
    required this.savePartial,
    required this.lowConfTitle,
    required this.allConfident,
    required this.noInternet,
    required this.downloadFailed,
    required this.badModelFile,
    required this.ocrFailedResumable,
    required this.ocrModelsBody,
    required this.downloadSizeBtn,
    required this.smallerModels,
    required this.downloadedOf,
    required this.stillNeeded,
    required this.pausedAt,
    required this.unfinishedJob,
    required this.toolPdfText,
    required this.toolPdfTextDesc,
    required this.pdfFromPhone,
    required this.pdfFromApp,
    required this.pdfTextIntro,
    required this.checkingPages,
    required this.textIsClean,
    required this.needsOcr,
    required this.reasonLegacy,
    required this.reasonPua,
    required this.reasonFffd,
    required this.reasonScanned,
    required this.reasonMostlyImages,
    required this.continueOcr,
    required this.ocrComing,
    required this.sampleLabel,
    required this.orderFixedNote,
    required this.pagesToConvert,
    required this.allPagesOpt,
    required this.rangeOpt,
    required this.fromLabel,
    required this.toLabel,
    required this.saveTo,
    required this.sameFolderAsPdf,
    required this.chooseFolder,
    required this.change,
    required this.askFolderHint,
    required this.appTextFolder,
    required this.startConvert,
    required this.backgroundNote,
    required this.convertDone,
    required this.convertFailed,
    required this.pdfPassword,
    required this.pdfDamaged,
    required this.openMd,
    required this.openTxt,
    required this.convertAnother,
    required this.stopConvertTitle,
    required this.stopConvertMsg,
    required this.stop,
    required this.keepGoing,
    required this.notifConverting,
    required this.invalidRange,
    required this.convertingPage,
    required this.timeLeft,
    required this.savedPages,
    required this.stoppedAt,
    required this.emptyPagesNote,
    required this.filterNoShadow,
    required this.filterCrisp,
    required this.captureSingle,
    required this.captureBatch,
    required this.processingOverlay,
    required this.croppingImage,
    required this.compare,
    required this.originalLabel,
    required this.allPages,
    required this.addPage,
    required this.retry,
    required this.pageFailed,
    required this.noPagesLeft,
    required this.dragToReorder,
    required this.pageOf,
    required this.savingPage,
    required this.skippedFailed,
    required this.flashOff,
    required this.flashAuto,
    required this.flashOn,
    required this.grid,
    required this.close,
    required this.discardShotsTitle,
    required this.discardShotsMsg,
    required this.keepScanning,
    required this.cameraDenied,
    required this.openSettings,
    required this.tryAgain,
    required this.cameraBusy,
    required this.noCamera,
    required this.retake,
    required this.capturedPages,
    required this.autoCropOn,
    required this.autoCropOff,
    required this.pageLimit,
    required this.autoCapture,
    required this.autoCaptureDesc,
    required this.haptics,
    required this.shutterSoundLabel,
    required this.cameraSection,
    required this.noShotsYet,
    required this.shotFailed,
    required this.retakeBanner,
    required this.pageLimitReached,
    required this.finishing,
  });

  final String appName;
  final String tagline;
  final String tools;
  final String toolScan;
  final String toolScanDesc;
  final String toolImageToPdf;
  final String toolImageToPdfDesc;
  final String toolMerge;
  final String toolMergeDesc;
  final String toolSplit;
  final String toolSplitDesc;
  final String toolCompress;
  final String toolCompressDesc;
  final String toolReorder;
  final String toolReorderDesc;
  final String toolNup;
  final String toolNupDesc;
  final String toolConvert;
  final String toolConvertDesc;
  final String soon;
  final String comingSoonTitle;
  final String comingSoonMsg;
  final String recentFiles;
  final String seeAll;
  final String noFilesYet;
  final String myFiles;
  final String camera;
  final String gallery;
  final String noPagesHint;
  final String savePdf;
  final String edit;
  final String delete;
  final String rotate;
  final String rotateLeft;
  final String rotateRight;
  final String crop;
  final String filter;
  final String done;
  final String cancel;
  final String resetCrop;
  final String filterOriginal;
  final String filterGray;
  final String filterBw;
  final String filterEnhance;
  final String processing;
  final String Function(int current, int total) processingOf;
  final String creatingPdf;
  final String fileName;
  final String pageSize;
  final String sizeA4;
  final String sizeLetter;
  final String sizeFit;
  final String save;
  final String share;
  final String open;
  final String saveToDevice;
  final String savedToDevice;
  final String saveFailed;
  final String discardTitle;
  final String discardMsg;
  final String discard;
  final String keepEditing;
  final String rename;
  final String deleteFileTitle;
  final String Function(String name) deleteFileMsg;
  final String settings;
  final String theme;
  final String themeSystem;
  final String themeLight;
  final String themeDark;
  final String language;
  final String pdfReady;
  final String Function(int n) page;
  final String Function(int n) pagesLabel;
  final String dragHint;
  final String noViewerApp;
  final String cropHint;
  final String invalidCrop;
  final String editPage;
  final String somethingWrong;
  final String offlineNote;
  final String nameEmpty;
  final String couldNotLoadImage;
  final String backToHome;
  final String toolBook;
  final String toolBookDesc;
  final String autoDetect;
  final String noDocFound;
  final String filterBrighten;
  final String adjust;
  final String brightness;
  final String contrast;
  final String removeHands;
  final String removeHandsDesc;
  final String flattenCurves;
  final String flattenDesc;
  final String applyToAll;
  final String appliedToAll;
  final String autoCrop;
  final String autoCropDesc;
  final String splitPages;
  final String sizeAuto;
  final String bookHint;
  final String reset;
  final String notifOcr;
  final String ocrModelsTitle;
  final String importModels;
  final String importModelsHint;
  final String modelsReadyLabel;
  final String startOcr;
  final String ocrSlowNote;
  final String resume;
  final String savePartial;
  final String lowConfTitle;
  final String allConfident;
  final String noInternet;
  final String downloadFailed;
  final String badModelFile;
  final String ocrFailedResumable;
  final String Function(String) ocrModelsBody;
  final String Function(String) downloadSizeBtn;
  final String Function(String) smallerModels;
  final String Function(String, String) downloadedOf;
  final String Function(String) stillNeeded;
  final String Function(int, int) pausedAt;
  final String Function(String, int, int) unfinishedJob;
  final String toolPdfText;
  final String toolPdfTextDesc;
  final String pdfFromPhone;
  final String pdfFromApp;
  final String pdfTextIntro;
  final String checkingPages;
  final String textIsClean;
  final String needsOcr;
  final String reasonLegacy;
  final String reasonPua;
  final String reasonFffd;
  final String reasonScanned;
  final String reasonMostlyImages;
  final String continueOcr;
  final String ocrComing;
  final String sampleLabel;
  final String orderFixedNote;
  final String pagesToConvert;
  final String allPagesOpt;
  final String rangeOpt;
  final String fromLabel;
  final String toLabel;
  final String saveTo;
  final String sameFolderAsPdf;
  final String chooseFolder;
  final String change;
  final String askFolderHint;
  final String appTextFolder;
  final String startConvert;
  final String backgroundNote;
  final String convertDone;
  final String convertFailed;
  final String pdfPassword;
  final String pdfDamaged;
  final String openMd;
  final String openTxt;
  final String convertAnother;
  final String stopConvertTitle;
  final String stopConvertMsg;
  final String stop;
  final String keepGoing;
  final String notifConverting;
  final String Function(int) invalidRange;
  final String Function(int, int) convertingPage;
  final String Function(String) timeLeft;
  final String Function(int) savedPages;
  final String Function(int, int) stoppedAt;
  final String Function(String) emptyPagesNote;
  final String filterNoShadow;
  final String filterCrisp;
  final String captureSingle;
  final String captureBatch;
  final String processingOverlay;
  final String croppingImage;
  final String compare;
  final String originalLabel;
  final String allPages;
  final String addPage;
  final String retry;
  final String pageFailed;
  final String noPagesLeft;
  final String dragToReorder;
  final String Function(int i, int n) pageOf;
  final String Function(int i, int n) savingPage;
  final String Function(int n) skippedFailed;
  final String flashOff;
  final String flashAuto;
  final String flashOn;
  final String grid;
  final String close;
  final String discardShotsTitle;
  final String discardShotsMsg;
  final String keepScanning;
  final String cameraDenied;
  final String openSettings;
  final String tryAgain;
  final String cameraBusy;
  final String noCamera;
  final String retake;
  final String capturedPages;
  final String autoCropOn;
  final String autoCropOff;
  final String pageLimit;
  final String autoCapture;
  final String autoCaptureDesc;
  final String haptics;
  final String shutterSoundLabel;
  final String cameraSection;
  final String noShotsYet;
  final String shotFailed;
  final String Function(int n) retakeBanner;
  final String Function(int n) pageLimitReached;
  final String Function(int n) finishing;

  static AppStrings of(String languageCode) => languageCode == 'bn' ? bn : en;

  static final en = AppStrings._(
    appName: 'ScanKit',
    tagline: 'Offline PDF & scanner toolkit',
    tools: 'Tools',
    toolScan: 'Scan',
    toolScanDesc: 'Camera or gallery to PDF',
    toolImageToPdf: 'Image to PDF',
    toolImageToPdfDesc: 'Turn photos into a PDF',
    toolMerge: 'Merge',
    toolMergeDesc: 'Combine PDFs & images',
    toolSplit: 'Split',
    toolSplitDesc: 'Extract pages or ranges',
    toolCompress: 'Compress',
    toolCompressDesc: 'Reduce PDF file size',
    toolReorder: 'Reorder',
    toolReorderDesc: 'Move, rotate, delete pages',
    toolNup: 'N-up',
    toolNupDesc: '2, 3 or 4 pages per sheet',
    toolConvert: 'Convert',
    toolConvertDesc: 'PDF to JPG / PNG',
    soon: 'Soon',
    comingSoonTitle: 'Coming soon',
    comingSoonMsg: 'This tool is planned for the next update. Scan and Image to PDF are ready to use now.',
    recentFiles: 'Recent PDFs',
    seeAll: 'See all',
    noFilesYet: 'No PDFs yet. Scan something to get started.',
    myFiles: 'My PDFs',
    camera: 'Camera',
    gallery: 'Gallery',
    noPagesHint: 'Add pages with the camera or from your gallery.',
    savePdf: 'Save PDF',
    edit: 'Edit',
    delete: 'Delete',
    rotate: 'Rotate',
    rotateLeft: 'Rotate left',
    rotateRight: 'Rotate right',
    crop: 'Crop',
    filter: 'Filter',
    done: 'Done',
    cancel: 'Cancel',
    resetCrop: 'Full page',
    filterOriginal: 'Original',
    filterGray: 'Grayscale',
    filterBw: 'B&W',
    filterEnhance: 'Magic Color',
    processing: 'Processing…',
    processingOf: (c, t) => 'Processing $c of $t…',
    creatingPdf: 'Creating PDF…',
    fileName: 'File name',
    pageSize: 'Page size',
    sizeA4: 'A4',
    sizeLetter: 'Letter',
    sizeFit: 'Fit image',
    save: 'Save',
    share: 'Share',
    open: 'Open',
    saveToDevice: 'Save to device',
    savedToDevice: 'Saved to device',
    saveFailed: 'Could not save the file',
    discardTitle: 'Discard scan?',
    discardMsg: 'Pages you have not saved as a PDF will be lost.',
    discard: 'Discard',
    keepEditing: 'Keep editing',
    rename: 'Rename',
    deleteFileTitle: 'Delete PDF?',
    deleteFileMsg: (n) => '"$n" will be deleted from ScanKit.',
    settings: 'Settings',
    theme: 'Theme',
    themeSystem: 'System',
    themeLight: 'Light',
    themeDark: 'Dark',
    language: 'Language',
    pdfReady: 'PDF ready',
    page: (n) => 'Page $n',
    pagesLabel: (n) => n == 1 ? '1 page' : '$n pages',
    dragHint: 'Long-press or drag the handle to reorder',
    noViewerApp: 'No app found to open PDFs',
    cropHint: 'Drag the corners to the edges of the document',
    invalidCrop: 'That crop shape is not valid',
    editPage: 'Edit page',
    somethingWrong: 'Something went wrong',
    offlineNote: 'Works fully offline · No ads · No account',
    nameEmpty: 'Please enter a name',
    couldNotLoadImage: 'Could not load this image',
    backToHome: 'Back to home',
    toolBook: 'Book scan',
    toolBookDesc: '2 pages at once, flattened',
    autoDetect: 'Auto',
    noDocFound: 'No page edges found. Adjust the corners by hand.',
    filterBrighten: 'Brighten',
    adjust: 'Adjust',
    brightness: 'Brightness',
    contrast: 'Contrast',
    removeHands: 'Remove fingers',
    removeHandsDesc: 'Paint out fingers holding the page edges',
    flattenCurves: 'Flatten curved page',
    flattenDesc: 'Straighten the curve near a book spine',
    applyToAll: 'Apply to all pages',
    appliedToAll: 'Applied to all pages',
    autoCrop: 'Auto crop',
    autoCropDesc: 'Detect page edges automatically after capture',
    splitPages: 'Split into 2 pages',
    sizeAuto: 'Auto',
    bookHint: 'Open the book flat and capture both pages in one photo. ScanKit splits, flattens and cleans them.',
    reset: 'Reset',
    notifOcr: 'Reading PDF with OCR',
    ocrModelsTitle: 'OCR models (one-time download)',
    importModels: 'Import model files from phone',
    importModelsHint: 'Pick ben.traineddata and eng.traineddata',
    modelsReadyLabel: 'OCR models ready. Works offline.',
    startOcr: 'Start OCR',
    ocrSlowNote: 'OCR reads every page as a picture, so it is slow: roughly 10–30 seconds per page. It keeps running in the background, and continues where it stopped if the app closes.',
    resume: 'Resume',
    savePartial: 'Save pages done so far',
    lowConfTitle: 'Low-confidence pages: please proofread',
    allConfident: 'All pages were read with good confidence.',
    noInternet: 'No internet connection. Connect once to download, or import the files.',
    downloadFailed:
        'Download failed. Try again; it continues where it stopped.',
    badModelFile:
        'That is not a valid model file (ben.traineddata / eng.traineddata).',
    ocrFailedResumable: 'OCR stopped because of an error. Your finished pages are kept; tap Resume to try again.',
    ocrModelsBody: (size) =>
        'Bangla + English, best accuracy: $size. After this, OCR works offline.',
    downloadSizeBtn: (size) => 'Download $size',
    smallerModels: (size) => 'Smaller models ($size, less accurate)',
    downloadedOf: (a, b) => '$a of $b',
    stillNeeded: (langs) => 'Still needed: $langs',
    pausedAt: (done, total) => 'Paused: $done of $total pages done.',
    unfinishedJob: (name, done, total) =>
        'Unfinished OCR: $name ($done of $total pages)',
    toolPdfText: 'PDF to Text',
    toolPdfTextDesc: 'Bangla & English · .md + .txt',
    pdfFromPhone: 'Choose PDF from phone',
    pdfFromApp: 'From ScanKit',
    pdfTextIntro: 'Turn a PDF into editable text, fully offline. Pages are saved one by one, so big books are fine.',
    checkingPages: 'Checking the first pages…',
    textIsClean: 'Text is clean. Converting directly.',
    needsOcr: 'This PDF needs OCR',
    reasonLegacy: 'The text uses an old Bangla font (like Bijoy / SutonnyMJ). Copying it gives broken letters, so the pages must be read as pictures.',
    reasonPua: 'The text uses unknown letter codes, so copying it gives wrong letters.',
    reasonFffd: 'Many letters in the text are unreadable.',
    reasonScanned:
        'The pages are pictures (scanned). There is no text to copy.',
    reasonMostlyImages: 'Most of the checked pages are pictures with no text.',
    continueOcr: 'Continue with OCR',
    ocrComing: 'OCR is coming in the next update. It will read Bangla and English from the page pictures, offline.',
    sampleLabel: 'Sample from the first pages',
    orderFixedNote:
        'Bangla letter order in this PDF will be fixed automatically.',
    pagesToConvert: 'Pages',
    allPagesOpt: 'All',
    rangeOpt: 'From – to',
    fromLabel: 'From',
    toLabel: 'To',
    saveTo: 'Save to',
    sameFolderAsPdf: 'Same folder as the PDF',
    chooseFolder: 'Choose folder',
    change: 'Change',
    askFolderHint: 'Android will ask you once to allow this folder.',
    appTextFolder: 'Documents › ScanKit',
    startConvert: 'Convert',
    backgroundNote: 'You can turn off the screen or leave the app. Progress is shown in the notification.',
    convertDone: 'Done',
    convertFailed: 'Conversion failed',
    pdfPassword:
        'This PDF is password protected. Password PDFs are not supported yet.',
    pdfDamaged: 'This file is not a valid PDF or is damaged.',
    openMd: 'Open .md',
    openTxt: 'Open .txt',
    convertAnother: 'Convert another PDF',
    stopConvertTitle: 'Stop converting?',
    stopConvertMsg: 'Pages finished so far stay saved.',
    stop: 'Stop',
    keepGoing: 'Keep going',
    notifConverting: 'Converting PDF to text',
    invalidRange: (n) => 'Enter pages from 1 to $n',
    convertingPage: (i, n) => 'Page $i of $n',
    timeLeft: (t) => 'About $t left',
    savedPages: (n) => n == 1 ? 'Saved 1 page' : 'Saved $n pages',
    stoppedAt: (a, b) => b < a
        ? 'Stopped. No pages were saved.'
        : 'Stopped. Pages $a–$b were saved.',
    emptyPagesNote: (list) =>
        'No text on pages $list (pictures?). OCR will be able to read these.',
    filterNoShadow: 'No Shadow',
    filterCrisp: 'Enhance',
    captureSingle: 'Single',
    captureBatch: 'Batch',
    processingOverlay: 'Processing...',
    croppingImage: 'Cropping Image...',
    compare: 'Compare',
    originalLabel: 'Original',
    allPages: 'All pages',
    addPage: 'Add page',
    retry: 'Retry',
    pageFailed: 'Could not process this page',
    noPagesLeft: 'No pages. Add a page to continue.',
    dragToReorder: 'Long-press and drag to reorder',
    pageOf: (i, n) => '$i/$n',
    savingPage: (i, n) => 'Saving page $i of $n…',
    skippedFailed: (n) => n == 1
        ? '1 page could not be processed and will be skipped.'
        : '$n pages could not be processed and will be skipped.',
    flashOff: 'Flash off',
    flashAuto: 'Flash auto',
    flashOn: 'Flash on',
    grid: 'Grid',
    close: 'Close',
    discardShotsTitle: 'Discard pictures?',
    discardShotsMsg: "Captured pictures can't be restored. Discard?",
    keepScanning: 'Keep scanning',
    cameraDenied: 'ScanKit needs camera access to scan documents.',
    openSettings: 'Open settings',
    tryAgain: 'Try again',
    cameraBusy: 'The camera is busy or unavailable. Close other camera apps and try again.',
    noCamera: 'No camera was found on this device.',
    retake: 'Retake',
    capturedPages: 'Captured pages',
    autoCropOn: 'Auto Crop: ON',
    autoCropOff: 'Auto Crop: OFF',
    pageLimit: 'Page limit',
    autoCapture: 'Auto capture',
    autoCaptureDesc: 'Capture when the page is steady (coming soon)',
    haptics: 'Vibrate on capture',
    shutterSoundLabel: 'Shutter sound',
    cameraSection: 'Camera',
    noShotsYet: 'No pages yet',
    shotFailed: 'Could not process this photo',
    retakeBanner: (n) => 'Retaking page $n. Take a new photo.',
    pageLimitReached: (n) => 'Page limit reached ($n pages)',
    finishing: (n) => 'Finishing $n…',
  );

  static final bn = AppStrings._(
    appName: 'ScanKit',
    tagline: 'অফলাইন পিডিএফ ও স্ক্যানার টুলকিট',
    tools: 'টুলস',
    toolScan: 'স্ক্যান',
    toolScanDesc: 'ক্যামেরা বা গ্যালারি থেকে পিডিএফ',
    toolImageToPdf: 'ছবি থেকে পিডিএফ',
    toolImageToPdfDesc: 'ছবিগুলো পিডিএফ বানান',
    toolMerge: 'একত্র করুন',
    toolMergeDesc: 'পিডিএফ ও ছবি জোড়া লাগান',
    toolSplit: 'ভাগ করুন',
    toolSplitDesc: 'পৃষ্ঠা বা রেঞ্জ আলাদা করুন',
    toolCompress: 'কমপ্রেস',
    toolCompressDesc: 'পিডিএফের সাইজ কমান',
    toolReorder: 'সাজান',
    toolReorderDesc: 'পৃষ্ঠা সরান, ঘোরান, মুছুন',
    toolNup: 'এন-আপ',
    toolNupDesc: 'এক শিটে ২, ৩ বা ৪ পৃষ্ঠা',
    toolConvert: 'কনভার্ট',
    toolConvertDesc: 'পিডিএফ থেকে JPG / PNG',
    soon: 'শীঘ্রই',
    comingSoonTitle: 'শীঘ্রই আসছে',
    comingSoonMsg: 'এই টুলটি পরের আপডেটে আসবে। স্ক্যান ও ছবি থেকে পিডিএফ এখনই ব্যবহার করা যাবে।',
    recentFiles: 'সাম্প্রতিক পিডিএফ',
    seeAll: 'সব দেখুন',
    noFilesYet: 'এখনো কোনো পিডিএফ নেই। শুরু করতে কিছু স্ক্যান করুন।',
    myFiles: 'আমার পিডিএফ',
    camera: 'ক্যামেরা',
    gallery: 'গ্যালারি',
    noPagesHint: 'ক্যামেরা বা গ্যালারি থেকে পৃষ্ঠা যোগ করুন।',
    savePdf: 'পিডিএফ সেভ',
    edit: 'এডিট',
    delete: 'মুছুন',
    rotate: 'ঘোরান',
    rotateLeft: 'বামে ঘোরান',
    rotateRight: 'ডানে ঘোরান',
    crop: 'ক্রপ',
    filter: 'ফিল্টার',
    done: 'সম্পন্ন',
    cancel: 'বাতিল',
    resetCrop: 'পুরো পৃষ্ঠা',
    filterOriginal: 'আসল',
    filterGray: 'গ্রেস্কেল',
    filterBw: 'সাদা-কালো',
    filterEnhance: 'ম্যাজিক কালার',
    processing: 'প্রসেস হচ্ছে…',
    processingOf: (c, t) => '$t এর মধ্যে $c প্রসেস হচ্ছে…',
    creatingPdf: 'পিডিএফ তৈরি হচ্ছে…',
    fileName: 'ফাইলের নাম',
    pageSize: 'পৃষ্ঠার সাইজ',
    sizeA4: 'A4',
    sizeLetter: 'Letter',
    sizeFit: 'ছবির মাপে',
    save: 'সেভ',
    share: 'শেয়ার',
    open: 'খুলুন',
    saveToDevice: 'ফোনে সেভ করুন',
    savedToDevice: 'ফোনে সেভ হয়েছে',
    saveFailed: 'ফাইল সেভ করা যায়নি',
    discardTitle: 'স্ক্যান বাদ দেবেন?',
    discardMsg: 'যে পৃষ্ঠাগুলো পিডিএফ হিসেবে সেভ হয়নি সেগুলো হারিয়ে যাবে।',
    discard: 'বাদ দিন',
    keepEditing: 'এডিট চালিয়ে যান',
    rename: 'নাম বদলান',
    deleteFileTitle: 'পিডিএফ মুছবেন?',
    deleteFileMsg: (n) => '"$n" ScanKit থেকে মুছে যাবে।',
    settings: 'সেটিংস',
    theme: 'থিম',
    themeSystem: 'সিস্টেম',
    themeLight: 'লাইট',
    themeDark: 'ডার্ক',
    language: 'ভাষা',
    pdfReady: 'পিডিএফ তৈরি',
    page: (n) => 'পৃষ্ঠা $n',
    pagesLabel: (n) => '$n পৃষ্ঠা',
    dragHint: 'সাজাতে লং-প্রেস করুন বা হ্যান্ডেল টেনে আনুন',
    noViewerApp: 'পিডিএফ খোলার কোনো অ্যাপ পাওয়া যায়নি',
    cropHint: 'কোণাগুলো টেনে কাগজের কিনারায় আনুন',
    invalidCrop: 'এই ক্রপ আকারটি সঠিক নয়',
    editPage: 'পৃষ্ঠা এডিট',
    somethingWrong: 'কিছু একটা ভুল হয়েছে',
    offlineNote: 'সম্পূর্ণ অফলাইন · বিজ্ঞাপন নেই · অ্যাকাউন্ট লাগবে না',
    nameEmpty: 'একটি নাম লিখুন',
    couldNotLoadImage: 'ছবিটি লোড করা যায়নি',
    backToHome: 'হোমে ফিরুন',
    toolBook: 'বই স্ক্যান',
    toolBookDesc: 'একসাথে ২ পৃষ্ঠা, সোজা করা',
    autoDetect: 'অটো',
    noDocFound: 'পৃষ্ঠার কিনারা পাওয়া যায়নি। কোণাগুলো হাতে ঠিক করুন।',
    filterBrighten: 'উজ্জ্বল',
    adjust: 'সমন্বয়',
    brightness: 'উজ্জ্বলতা',
    contrast: 'কনট্রাস্ট',
    removeHands: 'আঙুল মুছুন',
    removeHandsDesc: 'পৃষ্ঠার কিনারায় ধরা আঙুল মুছে দেয়',
    flattenCurves: 'বাঁকা পৃষ্ঠা সোজা করুন',
    flattenDesc: 'বইয়ের মাঝের বাঁক সোজা করে',
    applyToAll: 'সব পৃষ্ঠায় প্রয়োগ',
    appliedToAll: 'সব পৃষ্ঠায় প্রয়োগ হয়েছে',
    autoCrop: 'অটো ক্রপ',
    autoCropDesc: 'ছবি তোলার পর পৃষ্ঠার কিনারা নিজে থেকে খুঁজে নেয়',
    splitPages: '২ পৃষ্ঠায় ভাগ করুন',
    sizeAuto: 'অটো',
    bookHint: 'বইটি খুলে সমান করে রাখুন এবং এক ছবিতে দুই পৃষ্ঠা তুলুন। ScanKit নিজে ভাগ করবে, সোজা করবে ও পরিষ্কার করবে।',
    reset: 'রিসেট',
    notifOcr: 'OCR দিয়ে পিডিএফ পড়া হচ্ছে',
    ocrModelsTitle: 'OCR মডেল (একবার ডাউনলোড)',
    importModels: 'ফোন থেকে মডেল ফাইল আনুন',
    importModelsHint: 'ben.traineddata ও eng.traineddata বাছুন',
    modelsReadyLabel: 'OCR মডেল প্রস্তুত। অফলাইনে চলবে।',
    startOcr: 'OCR শুরু করুন',
    ocrSlowNote: 'OCR প্রতিটি পৃষ্ঠা ছবি হিসেবে পড়ে, তাই সময় লাগে: প্রতি পৃষ্ঠায় মোটামুটি ১০–৩০ সেকেন্ড। এটি ব্যাকগ্রাউন্ডে চলতে থাকে, আর অ্যাপ বন্ধ হলে যেখানে থেমেছিল সেখান থেকে আবার চলে।',
    resume: 'আবার চালু করুন',
    savePartial: 'এ পর্যন্ত হওয়া পৃষ্ঠা সেভ করুন',
    lowConfTitle: 'কম নিশ্চিত পৃষ্ঠা: একবার মিলিয়ে নিন',
    allConfident: 'সব পৃষ্ঠা ভালো নিশ্চয়তায় পড়া হয়েছে।',
    noInternet:
        'ইন্টারনেট সংযোগ নেই। ডাউনলোডের জন্য একবার সংযোগ দিন, অথবা ফাইল আনুন।',
    downloadFailed: 'ডাউনলোড ব্যর্থ হয়েছে। আবার চেষ্টা করুন; যেখানে থেমেছিল সেখান থেকে চলবে।',
    badModelFile: 'এটি সঠিক মডেল ফাইল নয় (ben.traineddata / eng.traineddata)।',
    ocrFailedResumable: 'একটি সমস্যার কারণে OCR থেমে গেছে। শেষ হওয়া পৃষ্ঠাগুলো রাখা আছে; আবার চেষ্টা করতে "আবার চালু করুন" চাপুন।',
    ocrModelsBody: (size) =>
        'বাংলা + ইংরেজি, সর্বোচ্চ নির্ভুলতা: $size। এরপর OCR অফলাইনে চলবে।',
    downloadSizeBtn: (size) => '$size ডাউনলোড করুন',
    smallerModels: (size) => 'ছোট মডেল ($size, কম নির্ভুল)',
    downloadedOf: (a, b) => '$b এর মধ্যে $a',
    stillNeeded: (langs) => 'এখনো দরকার: $langs',
    pausedAt: (done, total) => 'বিরতি: $total এর মধ্যে $done পৃষ্ঠা শেষ।',
    unfinishedJob: (name, done, total) =>
        'অসম্পূর্ণ OCR: $name ($total এর মধ্যে $done পৃষ্ঠা)',
    toolPdfText: 'পিডিএফ থেকে টেক্সট',
    toolPdfTextDesc: 'বাংলা ও ইংরেজি · .md + .txt',
    pdfFromPhone: 'ফোন থেকে পিডিএফ বাছুন',
    pdfFromApp: 'ScanKit থেকে',
    pdfTextIntro: 'পিডিএফকে এডিটযোগ্য টেক্সটে রূপান্তর করুন, সম্পূর্ণ অফলাইনে। পৃষ্ঠা একটি একটি করে সেভ হয়, তাই বড় বইও সমস্যা নয়।',
    checkingPages: 'প্রথম পৃষ্ঠাগুলো পরীক্ষা করা হচ্ছে…',
    textIsClean: 'টেক্সট পরিষ্কার। সরাসরি রূপান্তর করা হবে।',
    needsOcr: 'এই পিডিএফে OCR লাগবে',
    reasonLegacy: 'লেখাটি পুরোনো বাংলা ফন্টে (যেমন বিজয় / SutonnyMJ)। কপি করলে অক্ষর ভেঙে যায়, তাই পৃষ্ঠাগুলো ছবি হিসেবে পড়তে হবে।',
    reasonPua: 'লেখায় অজানা অক্ষর-কোড আছে, তাই কপি করলে ভুল অক্ষর আসে।',
    reasonFffd: 'লেখার অনেক অক্ষর পড়া যায় না।',
    reasonScanned: 'পৃষ্ঠাগুলো ছবি (স্ক্যান করা)। কপি করার মতো লেখা নেই।',
    reasonMostlyImages: 'পরীক্ষা করা বেশিরভাগ পৃষ্ঠা লেখাহীন ছবি।',
    continueOcr: 'OCR দিয়ে এগিয়ে যান',
    ocrComing: 'OCR পরের আপডেটে আসছে। এটি অফলাইনে পৃষ্ঠার ছবি থেকে বাংলা ও ইংরেজি পড়বে।',
    sampleLabel: 'প্রথম পৃষ্ঠাগুলো থেকে নমুনা',
    orderFixedNote:
        'এই পিডিএফের বাংলা অক্ষরের ক্রম স্বয়ংক্রিয়ভাবে ঠিক করা হবে।',
    pagesToConvert: 'পৃষ্ঠা',
    allPagesOpt: 'সব',
    rangeOpt: 'থেকে – পর্যন্ত',
    fromLabel: 'থেকে',
    toLabel: 'পর্যন্ত',
    saveTo: 'সেভ হবে',
    sameFolderAsPdf: 'পিডিএফের একই ফোল্ডারে',
    chooseFolder: 'ফোল্ডার বাছুন',
    change: 'বদলান',
    askFolderHint: 'এই ফোল্ডারের অনুমতি Android একবার চাইবে।',
    appTextFolder: 'Documents › ScanKit',
    startConvert: 'রূপান্তর শুরু',
    backgroundNote: 'স্ক্রিন বন্ধ করতে বা অ্যাপ থেকে বের হতে পারেন। অগ্রগতি নোটিফিকেশনে দেখা যাবে।',
    convertDone: 'সম্পন্ন',
    convertFailed: 'রূপান্তর ব্যর্থ হয়েছে',
    pdfPassword:
        'এই পিডিএফে পাসওয়ার্ড আছে। পাসওয়ার্ড পিডিএফ এখনো সমর্থিত নয়।',
    pdfDamaged: 'ফাইলটি সঠিক পিডিএফ নয় বা নষ্ট।',
    openMd: '.md খুলুন',
    openTxt: '.txt খুলুন',
    convertAnother: 'আরেকটি পিডিএফ',
    stopConvertTitle: 'রূপান্তর থামাবেন?',
    stopConvertMsg: 'এ পর্যন্ত শেষ হওয়া পৃষ্ঠাগুলো সেভ থাকবে।',
    stop: 'থামান',
    keepGoing: 'চালিয়ে যান',
    notifConverting: 'পিডিএফ থেকে টেক্সট হচ্ছে',
    invalidRange: (n) => '১ থেকে $n এর মধ্যে পৃষ্ঠা দিন',
    convertingPage: (i, n) => '$n এর মধ্যে $i নং পৃষ্ঠা',
    timeLeft: (t) => 'আনুমানিক $t বাকি',
    savedPages: (n) => '$nটি পৃষ্ঠা সেভ হয়েছে',
    stoppedAt: (a, b) => b < a
        ? 'থামানো হয়েছে। কোনো পৃষ্ঠা সেভ হয়নি।'
        : 'থামানো হয়েছে। $a–$b পৃষ্ঠা সেভ হয়েছে।',
    emptyPagesNote: (list) =>
        '$list পৃষ্ঠায় লেখা নেই (ছবি?)। OCR এগুলো পড়তে পারবে।',
    filterNoShadow: 'ছায়াহীন',
    filterCrisp: 'এনহ্যান্স',
    captureSingle: 'একক',
    captureBatch: 'ব্যাচ',
    processingOverlay: 'প্রসেস হচ্ছে...',
    croppingImage: 'ছবি ক্রপ হচ্ছে...',
    compare: 'তুলনা',
    originalLabel: 'আসল ছবি',
    allPages: 'সব পৃষ্ঠা',
    addPage: 'পৃষ্ঠা যোগ',
    retry: 'আবার চেষ্টা',
    pageFailed: 'এই পৃষ্ঠাটি প্রসেস করা যায়নি',
    noPagesLeft: 'কোনো পৃষ্ঠা নেই। চালিয়ে যেতে পৃষ্ঠা যোগ করুন।',
    dragToReorder: 'সাজাতে লং-প্রেস করে টানুন',
    pageOf: (i, n) => '$i/$n',
    savingPage: (i, n) => '$n এর মধ্যে $i নং পৃষ্ঠা সেভ হচ্ছে…',
    skippedFailed: (n) => '$nটি পৃষ্ঠা প্রসেস করা যায়নি, সেগুলো বাদ যাবে।',
    flashOff: 'ফ্ল্যাশ বন্ধ',
    flashAuto: 'ফ্ল্যাশ অটো',
    flashOn: 'ফ্ল্যাশ চালু',
    grid: 'গ্রিড',
    close: 'বন্ধ',
    discardShotsTitle: 'ছবিগুলো বাদ দেবেন?',
    discardShotsMsg: 'তোলা ছবিগুলো আর ফেরত আনা যাবে না। বাদ দেবেন?',
    keepScanning: 'স্ক্যান চালিয়ে যান',
    cameraDenied: 'ডকুমেন্ট স্ক্যান করতে ScanKit-এর ক্যামেরা অনুমতি দরকার।',
    openSettings: 'সেটিংস খুলুন',
    tryAgain: 'আবার চেষ্টা করুন',
    cameraBusy: 'ক্যামেরা ব্যস্ত বা পাওয়া যাচ্ছে না। অন্য ক্যামেরা অ্যাপ বন্ধ করে আবার চেষ্টা করুন।',
    noCamera: 'এই ডিভাইসে কোনো ক্যামেরা পাওয়া যায়নি।',
    retake: 'আবার তুলুন',
    capturedPages: 'তোলা পৃষ্ঠা',
    autoCropOn: 'অটো ক্রপ: চালু',
    autoCropOff: 'অটো ক্রপ: বন্ধ',
    pageLimit: 'পৃষ্ঠার সীমা',
    autoCapture: 'অটো ক্যাপচার',
    autoCaptureDesc: 'পৃষ্ঠা স্থির হলে নিজে ছবি তুলবে (শীঘ্রই আসছে)',
    haptics: 'ছবি তোলার সময় ভাইব্রেশন',
    shutterSoundLabel: 'শাটারের শব্দ',
    cameraSection: 'ক্যামেরা',
    noShotsYet: 'এখনো কোনো পৃষ্ঠা নেই',
    shotFailed: 'এই ছবিটি প্রসেস করা যায়নি',
    retakeBanner: (n) => 'পৃষ্ঠা $n আবার তোলা হচ্ছে। নতুন ছবি তুলুন।',
    pageLimitReached: (n) => 'পৃষ্ঠার সীমা পূর্ণ ($n পৃষ্ঠা)',
    finishing: (n) => '$nটি শেষ হচ্ছে…',
  );
}
