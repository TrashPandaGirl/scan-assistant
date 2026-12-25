// Windows Script Host / JScript. No visible console.
// Starts the assistant and stays in the background: if it crashes or is killed, it is started again.
var shell = new ActiveXObject("WScript.Shell");
var fs = new ActiveXObject("Scripting.FileSystemObject");
var dir = fs.GetParentFolderName(WScript.ScriptFullName);
var script = fs.BuildPath(dir, "ScanAssistant.ps1");
var windir = shell.ExpandEnvironmentStrings("%SystemRoot%");
var ps = windir + "\\System32\\WindowsPowerShell\\v1.0\\powershell.exe";
var command = '"' + ps + '" -NoLogo -NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + script + '"';

shell.CurrentDirectory = windir; // do not keep the program folder locked for the uninstaller
while (fs.FileExists(script)) {
    var started = new Date().getTime();
    var code = shell.Run(command, 0, true);
    if (code === 0 || code === 3) break; // ended on purpose / already running
    WScript.Sleep(new Date().getTime() - started < 60000 ? 30000 : 3000);
}
