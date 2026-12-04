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
