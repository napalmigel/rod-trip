@echo off
rem Builds dist\RodTripLauncher.exe with the C# compiler that is part of Windows 10 and 11. Nothing to install, nothing is downloaded.
setlocal
cd /d "%~dp0"
set NET=%WINDIR%\Microsoft.NET\Framework64\v4.0.30319
if not exist "%NET%\csc.exe" set NET=%WINDIR%\Microsoft.NET\Framework\v4.0.30319
if not exist "%NET%\csc.exe" echo The compiler of .NET Framework 4 is not here: %NET% & exit /b 1

set /p VERSION=<version.txt
if not exist ..\dist mkdir ..\dist
echo [assembly: System.Reflection.AssemblyVersion("%VERSION%")] > ..\dist\launcher-version.cs

"%NET%\csc.exe" /nologo /target:exe /platform:anycpu /optimize+ /warn:4 /out:..\dist\RodTripLauncher.exe ^
  /win32icon:..\assets\icon.ico /win32manifest:app.manifest /r:System.Web.Extensions.dll ^
  Program.cs Launcher.cs Screen.cs Places.cs Releases.cs Installer.cs Notes.cs ..\dist\launcher-version.cs
set RESULT=%ERRORLEVEL%
del ..\dist\launcher-version.cs
if %RESULT%==0 echo dist\RodTripLauncher.exe %VERSION%
exit /b %RESULT%
