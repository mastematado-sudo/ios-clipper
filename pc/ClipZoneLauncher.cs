using System;
using System.Diagnostics;
using System.IO;
using System.Windows.Forms;

namespace ClipZoneLauncher
{
    static class Program
    {
        [STAThread]
        static void Main()
        {
            string baseDir = AppDomain.CurrentDomain.BaseDirectory;
            string htmlPath = Path.Combine(baseDir, "web", "index.html");
            if (!File.Exists(htmlPath))
            {
                MessageBox.Show("Arquivo web\\index.html não encontrado.", "ClipZone", MessageBoxButtons.OK, MessageBoxIcon.Error);
                return;
            }
            string uri = new Uri(htmlPath).AbsoluteUri;
            string args = "--app=\"" + uri + "\" --window-size=440,860";
            string[] browsers = new string[]
            {
                Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFilesX86), @"Microsoft\Edge\Application\msedge.exe"),
                Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), @"Microsoft\Edge\Application\msedge.exe"),
                Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), @"Google\Chrome\Application\chrome.exe"),
                Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFilesX86), @"Google\Chrome\Application\chrome.exe")
            };
            foreach (string exe in browsers)
            {
                if (File.Exists(exe))
                {
                    try { Process.Start(new ProcessStartInfo { FileName = exe, Arguments = args, UseShellExecute = true }); return; } catch { }
                }
            }
            try { Process.Start(new ProcessStartInfo { FileName = htmlPath, UseShellExecute = true }); }
            catch (Exception ex) { MessageBox.Show(ex.Message, "ClipZone", MessageBoxButtons.OK, MessageBoxIcon.Error); }
        }
    }
}
