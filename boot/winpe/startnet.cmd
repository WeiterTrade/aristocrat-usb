@echo off
rem Aristocrat USB - auto-launch the rescue wizard inside WinPE.
rem Placed into WinPE as System32\startnet.cmd (replaces the default one).
wpeinit

rem Find the flash drive that holds the wizard.
for %%D in (C D E F G H I J K L M N O P Q R S T U V W Y Z) do (
  if exist "%%D:\TOOLS\wizard\wizard.hta" (
    start "" mshta.exe "%%D:\TOOLS\wizard\wizard.hta"
    goto :done
  )
)

echo Aristocrat USB wizard not found on the flash drive.
echo Open a command prompt and run reanimator.bat from the TOOLS folder.
:done
