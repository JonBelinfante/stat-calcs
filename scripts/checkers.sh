# script-kind: library
# Purpose: The standards checkers this project uses, with their published checksums (DEP-6).
# Requires: none

# Print one line each: language, version, SHA-256 of the checker file and release. The
# Markdown release tag, too long for its line here, is written as md.
checkers::list() {
  printf '%s\n' \
    'python 1.1.0 eaa5c3b7d330fea2fde543739ca5eae36a562c7bac44e252f0813700b1a36014 python-v1.1.0' \
    'bash 1.2.0 cf6ee3a822232b5f069886c5be475af1a9f4663cdd88c19620ad5c672d031012 v1.2.0' \
    'markdown 0.4.0 02eab53b7865d0172a7d5f1b5a674fcdf8f342b62e498ed10bdc2f84956c92ab md'
}
