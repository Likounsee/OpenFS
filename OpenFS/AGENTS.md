# Regles d'ingenierie OpenFS Secure (OBLIGATOIRE)
- **INTERDICTION ABSOLUE :** Ne lance JAMAIS Install-OpenFS-VMTest.ps1 et n'execute JAMAIS un fichier .c directement (.\OpenFSBitmapTests.c).
- **Tests host C :** Compile et execute les tests C dans windows-driver/ avec $cCompiler (ex: $cCompiler OpenFSBitmap.c OpenFSBitmapTests.c -I. -o test_bitmap.exe; .\test_bitmap.exe en incluant les .c dependants necessaires). Si aucun compilateur C n'est dans le PATH, verifie le code C attentivement et passe a la suite sans bloquer.
- **Edition :** Lis chaque fichier cible en entier avec Read avant Edit. Utilise Write (jamais Edit) pour mettre a jour PROGRESS.md.
- **PowerShell :** Utilise ; (jamais &&). Zero 	odo!(), zero unimplemented!().
