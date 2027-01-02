// Built with the Windows .NET Framework compiler. No shell or script host.
using System;
using System.IO;
using System.IO.Compression;
using System.Diagnostics;
using System.Collections.Generic;
using System.Threading;
using System.Text.RegularExpressions;

class Updater {
    static readonly string job = AppDomain.CurrentDomain.BaseDirectory;
    static readonly string stage = Path.Combine(job, "staging");
    static readonly string backup = Path.Combine(job, "backup");
    static string phase = "starting the updater";
    static string Marker(string name) { return Path.Combine(job, name); }
    static void Step(string name, string label) {
        phase = label;
        File.WriteAllText(Marker(name), "");
    }

    static void Copy(string from, string to) {
        Directory.CreateDirectory(Path.GetDirectoryName(to));
        File.Copy(from, to, true);
    }

    static void Clean(string path) {
        try { Directory.Delete(path, true); } catch (IOException) {} catch (UnauthorizedAccessException) {}
    }

    static string Extract(string zip, string version) {
        Step("extracting", "unpacking the download");
        Directory.CreateDirectory(stage);
        // ExtractToDirectory rejects paths outside staging and duplicate files.
        ZipFile.ExtractToDirectory(zip, stage);
        string source = stage;
        var dirs = Directory.GetDirectories(stage);
        if (!File.Exists(Path.Combine(stage, "Dremio.exe")) && dirs.Length == 1) source = dirs[0];
        Step("checking", "checking the new version");
        foreach (string required in new [] {"Dremio.exe", "DremioUpdater.exe", "flutter_windows.dll",
                                            @"data\icudtl.dat", @"data\app.so"}) {
            var file = new FileInfo(Path.Combine(source, required));
            if (!file.Exists || file.Length == 0) throw new InvalidDataException("Missing " + required);
        }
        if (!Directory.Exists(Path.Combine(source, @"data\flutter_assets")))
            throw new InvalidDataException("Missing Flutter assets.");
        var info = FileVersionInfo.GetVersionInfo(Path.Combine(source, "Dremio.exe"));
        if (!Regex.IsMatch(version, @"^\d+\.\d+\.\d+$") ||
            Regex.Match(info.ProductVersion ?? "", @"^\d+\.\d+\.\d+").Value != version)
            throw new InvalidDataException("The app version does not match the release.");
        return source;
    }

    static void Launch(string exe) {
        using (var app = Process.Start(new ProcessStartInfo(exe) {
            WorkingDirectory = Path.GetDirectoryName(exe), UseShellExecute = false
        })) {
            for (int i = 0; i < 225; i++) {
                if (app.WaitForExit(200)) throw new IOException("Dremio exited during startup.");
                app.Refresh();
                if (app.MainWindowHandle != IntPtr.Zero) return;
            }
            app.Kill();
            app.WaitForExit(5000);
            throw new IOException("Dremio did not open a window.");
        }
    }

    static void WaitForUnlock(string target, HashSet<string> originals) {
        for (int i = 0; ; i++) {
            try {
                foreach (var item in originals)
                    using (File.Open(Path.Combine(target, item), FileMode.Open, FileAccess.ReadWrite, FileShare.None)) {}
                return;
            } catch (IOException) {
                if (i >= 29) throw;
                Thread.Sleep(500);
            }
        }
    }

    static int Main(string[] args) {
        bool committed = false, closed = false, keepBackup = false;
        var originals = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        var touched = new Stack<string>();
        string target = null, exe = null;
        try {
            Step("started", "connecting to Dremio");
            if (args.Length != 3) throw new ArgumentException("Invalid update request.");
            using (var parent = Process.GetProcessById(int.Parse(args[0]))) {
                var handle = parent.Handle;
                exe = parent.MainModule.FileName;
                if (!String.Equals(Path.GetFileName(exe), "Dremio.exe", StringComparison.OrdinalIgnoreCase))
                    throw new InvalidOperationException("Expected a running Dremio app.");
                target = Path.GetDirectoryName(exe);
                var source = Extract(args[1], args[2]);
                Step("backing-up", "backing up the installed app");
                var files = new List<string>();
                foreach (string path in Directory.EnumerateFiles(source, "*", SearchOption.AllDirectories)) {
                    if (File.Exists(Marker("abort"))) return 2;
                    string item = path.Substring(source.Length + 1);
                    string current = Path.Combine(target, item);
                    if (File.Exists(current)) {
                        Copy(current, Path.Combine(backup, item));
                        originals.Add(item);
                    }
                    files.Add(item);
                }
                Step("ready", "waiting for Dremio to close");
                var timer = Stopwatch.StartNew();
                while (!File.Exists(Marker("commit"))) {
                    if (File.Exists(Marker("abort")) || timer.Elapsed.TotalSeconds >= 30) return 2;
                    if (parent.WaitForExit(100) && !File.Exists(Marker("commit"))) return 2;
                }
                committed = true;
                if (!parent.WaitForExit(30000)) throw new IOException("Dremio is still running.");
                closed = true;
                phase = "waiting for Windows to release files";
                WaitForUnlock(target, originals);
                phase = "installing the update";
                foreach (var item in files) {
                    touched.Push(item);
                    Copy(Path.Combine(source, item), Path.Combine(target, item));
                }
                phase = "reopening Dremio";
                Launch(exe);
                try { File.Delete(args[1]); } catch (Exception) {}
                return 0;
            }
        } catch (Exception error) {
            string reason = "Update failed while " + phase + ". " + error.Message;
            bool changed = touched.Count > 0;
            foreach (string item in touched) {
                try {
                    string current = Path.Combine(target, item);
                    if (originals.Contains(item)) Copy(Path.Combine(backup, item), current);
                    else File.Delete(current);
                } catch (Exception) { keepBackup = true; }
            }
            if (keepBackup) reason += " Recovery incomplete. Backup in " + backup;
            else if (changed) reason += " The previous version was restored.";
            try { File.WriteAllText(Marker("error.txt"), reason); } catch (Exception) {}
            if (committed) {
                try { File.WriteAllText(Path.Combine(Path.GetTempPath(), "dremio-update.log"), reason); } catch (Exception) {}
            }
            if (closed && !keepBackup) {
                try { Launch(exe); }
                catch (Exception) { keepBackup = true; }
            }
            if (keepBackup) System.Windows.Forms.MessageBox.Show(reason + "\nCheck " + backup, "Dremio update");
            return 1;
        } finally {
            Clean(stage);
            if (!keepBackup) Clean(backup);
        }
    }
}
