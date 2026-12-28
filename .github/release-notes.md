## Update 1.4.5

**New:**
* Pair without a computer (iOS 27 and later): Quill makes the pairing file on your iPhone, from My iPhone, Settings → Installation Method or Built-in JIT
* Setup (the first row under Settings → Installation) shows what's done and what's left: your certificate, pairing, VPN and notifications
* The Library warns when an installed app (or Quill) stops opening within 3 days, with a button to re-sign and install it
* Pair Again reminder: changing your passcode breaks Quill's pairing, and Quill now notices and offers to fix it

**Changed:**
* Set Up WireGuard is one centered screen with three short steps
* My iPhone is tidier, says right away when the VPN is off, and loads by itself once it connects
* Swipe to delete on My iPhone works like the Library's
* Cleaner New Certificate and Apple ID screens

**Removed:**
* Weekly Summary, the Sunday notification

**Fixed:**
* Apple ID sign-in said your account information was wrong even when it was right (-20970)
* Apple ID sign-in no longer spins forever on a slow helper server, and retries if Apple refuses a setup
* The X on My iPhone → Set Up WireGuard now closes the screen
* An idevice install that failed because the VPN was off no longer makes every later one fail until Quill is reopened
