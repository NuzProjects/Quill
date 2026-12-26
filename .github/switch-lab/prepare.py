# Temporary. Copies the real switch code, old and new, into a small test app.
import shutil, subprocess, pathlib
lab = pathlib.Path('.github/switch-lab')
path = 'Quill/Features/Library/MyPhone/MyPhoneSections.swift'
start, end = '/// The switch at the top of the Library', '/// Fades content out as the switch leaves it'
new = open(path).read()
old = subprocess.check_output(['git', 'show', 'origin/main:' + path], text=True)
def chunk(s): return s[s.index(start):s.index(end)]
enum = new[new.index('/// Whether the Library tab'):new.index(start)]
head = 'import SwiftUI\n\n'
(lab / 'App/Section.swift').write_text(head + enum)
(lab / 'App/SwitchOld.swift').write_text(head + chunk(old))
(lab / 'App/SwitchNew.swift').write_text(head + chunk(new))
for f in ['Views/NBSection.swift', 'Views/NBListAdaptable.swift', 'Views/NBNavigationView.swift', 'Views/NBRowSeparators.swift']:
    shutil.copy('NimbleKit/Sources/NimbleViews/' + f, lab / 'App')
shutil.copy('NimbleKit/Sources/NimbleExtensions/View/View+platformDrawerPlacement.swift', lab / 'App')
