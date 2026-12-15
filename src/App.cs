using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Interop;
using System.Windows.Markup;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using Microsoft.Win32;
using Forms = System.Windows.Forms;

[assembly: AssemblyDescription("Create symbolic links to files and folders")]

namespace LinkStudio {
    internal static class Native {
        [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
        [return: MarshalAs(UnmanagedType.U1)]
        internal static extern bool CreateSymbolicLink(string link, string target, int flags);
        [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
        internal static extern uint GetFileAttributes(string path);
        [DllImport("dwmapi.dll")]
        internal static extern int DwmSetWindowAttribute(IntPtr window, int attribute, ref int value, int size);
    }
    public static class Links {
        public static string Create(string source, string destination, string name) {
            if (String.IsNullOrWhiteSpace(source) || (!File.Exists(source) && !Directory.Exists(source)))
                throw new ArgumentException("Choose an existing source file or folder.");
            if (String.IsNullOrWhiteSpace(destination) || !Directory.Exists(destination))
                throw new ArgumentException("Choose an existing destination folder.");
            if (String.IsNullOrWhiteSpace(name) || name == "." || name == ".." ||
                name.IndexOfAny(Path.GetInvalidFileNameChars()) >= 0 || name.EndsWith(".") || name.EndsWith(" ") ||
                System.Text.RegularExpressions.Regex.IsMatch(name, @"^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(\.|$)", System.Text.RegularExpressions.RegexOptions.IgnoreCase))
                throw new ArgumentException("Enter a valid link name without slashes, reserved names, or a trailing dot or space.");
            string target = Path.GetFullPath(source);
            string link = Path.Combine(Path.GetFullPath(destination), name);
            uint attributes = Native.GetFileAttributes(link);
            int existsError = Marshal.GetLastWin32Error();
            if (attributes != UInt32.MaxValue)
                throw new IOException("An item with this name already exists. Choose a different link name.");
            if (existsError != 2 && existsError != 3) throw new Win32Exception(existsError);
            int flags = Directory.Exists(target) ? 1 : 0;
            bool created = Native.CreateSymbolicLink(link, target, flags | 2);
            int error = Marshal.GetLastWin32Error();
            if (!created && error == 87) {
                created = Native.CreateSymbolicLink(link, target, flags);
                error = Marshal.GetLastWin32Error();
            }
            if (!created) {
                if (error == 1314) throw new UnauthorizedAccessException("Windows is not allowing this account to create symbolic links. Turn on Developer Mode in Settings > System > For developers, then try again.");
                throw new Win32Exception(error, "Windows could not create the symbolic link. " + new Win32Exception(error).Message);
            }
            return link;
        }
    }
    public sealed class MainWindowController {
        public readonly Window Window;
        public readonly Dictionary<string, FrameworkElement> Controls = new Dictionary<string, FrameworkElement>();
        readonly DispatcherTimer themeTimer = new DispatcherTimer();
        string activeTheme;
        public bool MonitoringTheme { get { return themeTimer.IsEnabled; } }
        TextBox Input(string name) { return (TextBox)Controls[name]; }
        Button Action(string name) { return (Button)Controls[name]; }
        public MainWindowController(string destination, string source, string name, bool clipboard) {
            using (Stream stream = Assembly.GetExecutingAssembly().GetManifestResourceStream("LinkStudio.MainWindow.xaml")) {
                Window = (Window)XamlReader.Load(stream);
            }
            var title = (AssemblyTitleAttribute)Attribute.GetCustomAttribute(Assembly.GetExecutingAssembly(), typeof(AssemblyTitleAttribute));
            Window.Title = title.Title;
            ((TextBlock)Window.FindName("AppTitle")).Text = title.Title;
            foreach (string id in new [] { "Source", "Destination", "LinkName", "Folder", "File", "Clipboard", "Browse", "LinkPreview", "Status", "Feedback", "Close", "Create" })
                Controls[id] = (FrameworkElement)Window.FindName(id);
            using (Stream stream = Assembly.GetExecutingAssembly().GetManifestResourceStream("LinkStudio.link.ico")) {
                Window.Icon = BitmapFrame.Create(stream, BitmapCreateOptions.None, BitmapCacheOption.OnLoad);
            }
            Input("Destination").Text = destination;
            Input("Source").TextChanged += delegate {
                string path = Input("Source").Text.TrimEnd('\\', '/');
                try { Input("LinkName").Text = Path.GetFileName(path); }
                catch (ArgumentException) { Input("LinkName").Text = ""; }
                UpdatePreview();
            };
            Input("Destination").TextChanged += delegate { UpdatePreview(); };
            Input("LinkName").TextChanged += delegate { UpdatePreview(); };
            Action("Folder").Click += delegate { string path = ChooseFolder("Choose the original folder"); if (path != null) Input("Source").Text = path; };
            Action("Browse").Click += delegate { string path = ChooseFolder("Choose where to place the new link"); if (path != null) Input("Destination").Text = path; };
            Action("File").Click += delegate {
                var dialog = new OpenFileDialog { Title = "Choose the original file", CheckFileExists = true };
                if (dialog.ShowDialog(Window) == true) Input("Source").Text = dialog.FileName;
            };
            Action("Clipboard").Click += delegate { ReadClipboard(); };
            Action("Close").Click += delegate { Window.Close(); };
            Action("Create").Click += delegate {
                try { SetStatus("Link created successfully: " + Links.Create(Input("Source").Text, Input("Destination").Text, Input("LinkName").Text), false); }
                catch (Exception ex) { SetStatus(ex.Message, true); }
            };
            Input("Source").Text = source ?? "";
            if (!String.IsNullOrEmpty(name)) Input("LinkName").Text = name;
            UpdatePreview();
            ApplyTheme(GetSystemTheme());
            themeTimer.Interval = TimeSpan.FromSeconds(2);
            themeTimer.Tick += delegate { string theme = GetSystemTheme(); if (theme != activeTheme) ApplyTheme(theme); };
            Window.SourceInitialized += delegate { ApplyTitleBar(); themeTimer.Start(); };
            Window.Closed += delegate { themeTimer.Stop(); };
            if (clipboard) ReadClipboard();
        }
        string ChooseFolder(string description) {
            using (var dialog = new Forms.FolderBrowserDialog { Description = description }) {
                var owner = new Forms.NativeWindow();
                owner.AssignHandle(new WindowInteropHelper(Window).Handle);
                try { return dialog.ShowDialog(owner) == Forms.DialogResult.OK ? dialog.SelectedPath : null; }
                finally { owner.ReleaseHandle(); }
            }
        }
        void ReadClipboard() {
            try {
                if (!Clipboard.ContainsFileDropList()) throw new InvalidOperationException("Copy a file or folder in File Explorer first, then choose Use clipboard.");
                var paths = Clipboard.GetFileDropList();
                if (paths.Count == 0) throw new InvalidOperationException("Copy a file or folder in File Explorer first, then choose Use clipboard.");
                Input("Source").Text = paths[0];
                SetStatus(paths.Count > 1 ? "Using the first copied item. Create additional links one at a time." : "Clipboard source loaded. Review the destination and link name.", false);
            } catch (Exception ex) { SetStatus(ex.Message, true); }
        }
        void UpdatePreview() {
            ((TextBlock)Controls["LinkPreview"]).Text = Input("Destination").Text.TrimEnd('\\') + "\\" + Input("LinkName").Text;
            Action("Create").IsEnabled = !String.IsNullOrWhiteSpace(Input("Source").Text) && !String.IsNullOrWhiteSpace(Input("Destination").Text) && !String.IsNullOrWhiteSpace(Input("LinkName").Text);
        }
        public void SetStatus(string message, bool error) {
            var status = (TextBlock)Controls["Status"];
            status.Text = message;
            status.SetResourceReference(TextBlock.ForegroundProperty, error ? "ErrorText" : "AccentText");
        }
        public static string GetSystemTheme() {
            try {
                using (RegistryKey key = Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize")) {
                    if (key != null && Convert.ToInt32(key.GetValue("AppsUseLightTheme", 1)) == 0) return "Dark";
                }
            } catch (System.Security.SecurityException) { }
            return "Light";
        }
        public void ApplyTheme(string theme) {
            bool dark = theme == "Dark";
            string[] keys = { "WindowBackground", "SurfaceBackground", "InputBackground", "Text", "MutedText", "Border", "SurfaceBorder", "AccentText", "AccentFill", "AccentForeground", "Focus", "PreviewBackground", "ErrorText" };
            string[] light = { "#F3F6FA", "#FFFFFF", "#F8FAFC", "#182B40", "#63758A", "#CDD8E3", "#E0E7EF", "#0B8178", "#0B8178", "#FFFFFF", "#0B8B80", "#EFF7F6", "#B22222" };
            string[] night = { "#181C22", "#222830", "#191F26", "#EDF2F7", "#ADBCCD", "#455363", "#36414F", "#70DCCE", "#0B8178", "#FFFFFF", "#70DCCE", "#1B3636", "#FFAAAA" };
            string[] colors = dark ? night : light;
            for (int i = 0; i < keys.Length; i++) {
                var brush = (SolidColorBrush)new BrushConverter().ConvertFromString(colors[i]);
                brush.Freeze(); Window.Resources[keys[i]] = brush;
            }
            activeTheme = theme;
            ApplyTitleBar();
        }
        void ApplyTitleBar() {
            IntPtr handle = new WindowInteropHelper(Window).Handle;
            if (handle == IntPtr.Zero) return;
            int value = activeTheme == "Dark" ? 1 : 0;
            if (Native.DwmSetWindowAttribute(handle, 20, ref value, 4) != 0) Native.DwmSetWindowAttribute(handle, 19, ref value, 4);
        }
    }
    public static class Program {
        [STAThread]
        public static int Main(string[] args) {
            try {
                string destination = Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments), source = null, name = null;
                bool clipboard = false;
                for (int i = 0; i < args.Length; i++) {
                    if (args[i] == "--clipboard") clipboard = true;
                    else if (args[i] == "--destination" && i + 1 < args.Length) destination = args[++i];
                    else if (args[i] == "--source" && i + 1 < args.Length) source = args[++i];
                    else if (args[i] == "--name" && i + 1 < args.Length) name = args[++i];
                    else throw new ArgumentException("Unknown or incomplete startup argument: " + args[i]);
                }
                if (String.IsNullOrWhiteSpace(destination)) destination = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
                var app = new Application();
                var controller = new MainWindowController(destination, source, name, clipboard);
                return app.Run(controller.Window);
            } catch (Exception ex) {
                MessageBox.Show(ex.Message, "Symbolic Link Creator", MessageBoxButton.OK, MessageBoxImage.Error);
                return 1;
            }
        }
    }
}
