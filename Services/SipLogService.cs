using System.IO;
using System.Net.Http;
using System.Net.Sockets;
using System.Security.Authentication;
using System.Text;
using System.Threading.Channels;

namespace CallAnalog.Softphone.Services;

public sealed class SipLogService : IDisposable
{
    private const int MaxQueuedLines = 4096;
    private const int RetentionDays = 30;
    private const string DailyFilePrefix = "softphone-";

    private readonly string _logsFolderPath;
    private readonly Channel<string> _queue;
    private readonly CancellationTokenSource _cts = new();
    private readonly Task _writerTask;
    private readonly object _pathSync = new();
    private DateTime _currentDate = DateTime.MinValue;
    private string _currentFilePath = string.Empty;
    private bool _disposed;

    public SipLogService(UserSettingsService settingsService)
    {
        _logsFolderPath = settingsService.LogsFolderPath;
        Directory.CreateDirectory(_logsFolderPath);
        _currentFilePath = GetPathForDate(DateTime.Now.Date);
        _queue = Channel.CreateBounded<string>(new BoundedChannelOptions(MaxQueuedLines)
        {
            FullMode = BoundedChannelFullMode.DropOldest,
            SingleReader = true,
            SingleWriter = false
        });
        _writerTask = Task.Factory.StartNew(
            WriteLoop,
            CancellationToken.None,
            TaskCreationOptions.LongRunning,
            TaskScheduler.Default);
        PurgeOldLogs();
    }

    public string LogsFolderPath => _logsFolderPath;

    public string LogFilePath
    {
        get
        {
            lock (_pathSync)
            {
                return string.IsNullOrEmpty(_currentFilePath)
                    ? GetPathForDate(DateTime.Now.Date)
                    : _currentFilePath;
            }
        }
    }

    public void Debug(string message) => Write("DEBUG", null, null, message);

    public void Debug(SipLogTag tag, string message) => Write("DEBUG", tag, null, message);

    public void Info(string message) => Write("INFO", null, null, message);

    public void Info(SipLogTag tag, string message) => Write("INFO", tag, null, message);

    public void Info(SipLogTag tag, string eventName, string message) =>
        Write("INFO", tag, eventName, message);

    public void Warn(string message) => Write("WARN", null, null, message);

    public void Warn(SipLogTag tag, string message) => Write("WARN", tag, null, message);

    public void Warn(SipLogTag tag, string eventName, string message) =>
        Write("WARN", tag, eventName, message);

    public void Error(string message) => Write("ERROR", null, null, message);

    public void Error(SipLogTag tag, string message) => Write("ERROR", tag, null, message);

    public void Error(SipLogTag tag, string eventName, string message) =>
        Write("ERROR", tag, eventName, message);

    public void Error(SipLogTag tag, string eventName, Exception exception, string message) =>
        Write("ERROR", tag, eventName, FormatException(message, exception));

    public void CustomerError(SipLogTag tag, string whatHappened, string whatToTry)
    {
        Write("ERROR", tag, "CustomerError", whatHappened);
        Write("INFO", tag, "WhatToTry", $"What to try: {whatToTry}");
    }

    public void BeginSection(string title) => Enqueue($"========== {title.ToUpperInvariant()} ==========");

    public void EndSection(string title) => Enqueue($"========== {title.ToUpperInvariant()} END ==========");

    public void Comment(string message) => Enqueue($"// {message}");

    public void WriteStartupBanner(string? extension = null)
    {
        BeginSection("APPLICATION START");
        Info(SipLogTag.Startup, "ApplicationStarted", $"CallAnalog Softphone {BuildInfo.FullBuildLabel}");
        Info(SipLogTag.Startup, "ApplicationStarted", $"OS: {Environment.OSVersion} · Machine: {Environment.MachineName}");
        Info(SipLogTag.Startup, "ApplicationStarted", $".NET runtime: {Environment.Version}");
        Info(SipLogTag.Startup, "ApplicationStarted", $"Log folder: {_logsFolderPath}");
        if (!string.IsNullOrWhiteSpace(extension))
        {
            Info(SipLogTag.Startup, "ApplicationStarted", $"Remembered extension: {extension}");
        }

        Comment("Structured log for sign-in, SIP registration, calls, and network events.");
        Comment("Passwords, tokens, SIP credentials, and phone numbers are redacted.");
        EndSection("APPLICATION START");
    }

    public void EnsureLogFileExists()
    {
        var path = LogFilePath;
        Directory.CreateDirectory(_logsFolderPath);
        if (!File.Exists(path))
        {
            Enqueue($"// CallAnalog log created {DateTime.Now:yyyy-MM-dd HH:mm:ss}");
        }
    }

    public void LogWireOut(string statusLine, string body)
    {
        Info(SipLogTag.Wire, "SipOut", $"SIP OUT {statusLine}");
        AppendWireBody(body);
    }

    public void LogWireIn(string shortDescription, string body)
    {
        Info(SipLogTag.Wire, "SipIn", $"SIP IN {shortDescription}");
        AppendWireBody(body);
    }

    public void Flush()
    {
        _queue.Writer.TryComplete();
        try
        {
            _writerTask.Wait(TimeSpan.FromSeconds(2));
        }
        catch
        {
            // Best-effort drain on shutdown.
        }
    }

    public void Dispose()
    {
        if (_disposed)
        {
            return;
        }

        _disposed = true;
        _cts.Cancel();
        Flush();
        _cts.Dispose();
    }

    private void AppendWireBody(string body)
    {
        foreach (var line in SipLogRedaction.Redact(body).Split('\n'))
        {
            var trimmed = line.TrimEnd('\r');
            if (!string.IsNullOrWhiteSpace(trimmed))
            {
                Info(SipLogTag.Wire, trimmed);
            }
        }
    }

    private void Write(string level, SipLogTag? tag, string? eventName, string message)
    {
        var tagPrefix = tag is { } value && value != SipLogTag.General
            ? $"[{value.ToString().ToUpperInvariant()}] "
            : string.Empty;
        var eventPrefix = string.IsNullOrWhiteSpace(eventName)
            ? string.Empty
            : $"[{eventName}] ";
        Enqueue($"{DateTime.Now:yyyy-MM-dd HH:mm:ss.fff} [{level}] {tagPrefix}{eventPrefix}{SipLogRedaction.Redact(message)}");
    }

    private static string FormatException(string message, Exception exception)
    {
        var builder = new StringBuilder();
        builder.Append(message);
        var depth = 0;
        for (var current = exception; current is not null; current = current.InnerException)
        {
            builder.AppendLine();
            builder.Append('[')
                .Append(depth == 0 ? "exception" : $"inner:{depth}")
                .Append("] ")
                .Append(current.GetType().FullName)
                .Append(": ")
                .Append(current.Message)
                .Append(" HRESULT=0x")
                .Append(current.HResult.ToString("X8"));

            if (current is HttpRequestException http && http.StatusCode is { } httpStatus)
            {
                builder.Append(" HttpStatus=").Append((int)httpStatus).Append(' ').Append(httpStatus);
            }

            if (current is SocketException socket)
            {
                builder.Append(" SocketError=").Append(socket.SocketErrorCode)
                    .Append(" Native=").Append(socket.NativeErrorCode);
            }

            if (current is AuthenticationException)
            {
                builder.Append(" (TLS/authentication)");
            }

            builder.AppendLine();
            if (!string.IsNullOrWhiteSpace(current.StackTrace))
            {
                builder.Append(current.StackTrace);
            }

            depth++;
        }

        return builder.ToString();
    }

    private void Enqueue(string line)
    {
        if (_disposed)
        {
            return;
        }

        _queue.Writer.TryWrite(line);
    }

    private void WriteLoop()
    {
        try
        {
            while (_queue.Reader.WaitToReadAsync(_cts.Token).AsTask().GetAwaiter().GetResult())
            {
                while (_queue.Reader.TryRead(out var line))
                {
                    AppendLine(line);
                }
            }
        }
        catch (OperationCanceledException)
        {
        }
        catch
        {
        }

        while (_queue.Reader.TryRead(out var remaining))
        {
            AppendLine(remaining);
        }
    }

    private void AppendLine(string line)
    {
        try
        {
            var path = EnsureCurrentFile();
            File.AppendAllText(path, line + Environment.NewLine);
        }
        catch
        {
            // Logging must never throw into UI or audio threads.
        }
    }

    private string EnsureCurrentFile()
    {
        var today = DateTime.Now.Date;
        lock (_pathSync)
        {
            if (_currentDate != today || string.IsNullOrEmpty(_currentFilePath))
            {
                _currentDate = today;
                _currentFilePath = GetPathForDate(today);
                Directory.CreateDirectory(_logsFolderPath);
                PurgeOldLogs();
            }

            return _currentFilePath;
        }
    }

    private string GetPathForDate(DateTime date) =>
        Path.Combine(_logsFolderPath, $"{DailyFilePrefix}{date:yyyy-MM-dd}.log");

    private void PurgeOldLogs()
    {
        try
        {
            var cutoff = DateTime.Now.Date.AddDays(-RetentionDays);
            foreach (var file in Directory.GetFiles(_logsFolderPath, $"{DailyFilePrefix}*.log"))
            {
                var name = Path.GetFileNameWithoutExtension(file);
                var stamp = name.Length > DailyFilePrefix.Length
                    ? name[DailyFilePrefix.Length..]
                    : string.Empty;
                if (DateTime.TryParse(stamp, out var fileDate) && fileDate.Date < cutoff)
                {
                    File.Delete(file);
                }
            }

            foreach (var leftover in Directory.GetFiles(_logsFolderPath, "sip.log*"))
            {
                var info = new FileInfo(leftover);
                if (info.LastWriteTime < cutoff)
                {
                    File.Delete(leftover);
                }
            }
        }
        catch
        {
        }
    }
}
