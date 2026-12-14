using System.Text.RegularExpressions;

namespace CallAnalog.Softphone.Services;

internal static class SipLogRedaction
{
    private static readonly Regex AuthorizationHeaderRegex = new(@"(?i)(Authorization:\s*)(.+)", RegexOptions.Multiline);
    private static readonly Regex ProxyAuthorizationHeaderRegex = new(@"(?i)(Proxy-Authorization:\s*)(.+)", RegexOptions.Multiline);
    private static readonly Regex WwwAuthenticateHeaderRegex = new(@"(?i)(WWW-Authenticate:\s*)(.+)", RegexOptions.Multiline);
    private static readonly Regex ProxyAuthenticateHeaderRegex = new(@"(?i)(Proxy-Authenticate:\s*)(.+)", RegexOptions.Multiline);
    private static readonly Regex DigestResponseRegex = new(@"(?i)(response\s*=\s*"")[^""]+("")", RegexOptions.Multiline);
    private static readonly Regex DigestUriRegex = new(@"(?i)(uri\s*=\s*"")[^""]+("")", RegexOptions.Multiline);
    private static readonly Regex SecretJsonRegex = new(
        @"(?i)(""(?:password|secret|passwd|pwd|token|access_token|refresh_token|authorization|sipPassword|smtpPassword)""\s*:\s*"")[^""]*("")",
        RegexOptions.Compiled);
    private static readonly Regex SecretAssignmentRegex = new(
        @"(?i)\b(password|secret|passwd|pwd|token|authorization|sip.?password)\s*[:=]\s*([^\s,;]+)",
        RegexOptions.Compiled);
    private static readonly Regex BearerRegex = new(@"(?i)\b(bearer\s+)[A-Za-z0-9._\-+=/]+", RegexOptions.Compiled);
    private static readonly Regex SipUserRegex = new(@"(?i)(sip:)([^@;\s>]+)(@)", RegexOptions.Compiled);
    private static readonly Regex PhoneRegex = new(@"\+?\d[\d\-\s()]{6,}\d", RegexOptions.Compiled);

    public static string Redact(string message)
    {
        if (string.IsNullOrEmpty(message))
        {
            return message;
        }

        var redacted = AuthorizationHeaderRegex.Replace(message, "$1[REDACTED]");
        redacted = ProxyAuthorizationHeaderRegex.Replace(redacted, "$1[REDACTED]");
        redacted = WwwAuthenticateHeaderRegex.Replace(redacted, "$1[REDACTED]");
        redacted = ProxyAuthenticateHeaderRegex.Replace(redacted, "$1[REDACTED]");
        redacted = DigestResponseRegex.Replace(redacted, "$1[REDACTED]$2");
        redacted = DigestUriRegex.Replace(redacted, "$1[REDACTED]$2");
        redacted = SecretJsonRegex.Replace(redacted, "$1[REDACTED]$2");
        redacted = SecretAssignmentRegex.Replace(redacted, "$1=[REDACTED]");
        redacted = BearerRegex.Replace(redacted, "$1[REDACTED]");
        redacted = SipUserRegex.Replace(redacted, m =>
        {
            var user = m.Groups[2].Value;
            return m.Groups[1].Value + MaskPhone(user) + m.Groups[3].Value;
        });
        redacted = PhoneRegex.Replace(redacted, m => MaskPhone(m.Value));
        return redacted;
    }

    public static string MaskPhone(string? value)
    {
        if (string.IsNullOrWhiteSpace(value))
        {
            return string.Empty;
        }

        var digits = new string(value.Where(char.IsDigit).ToArray());
        if (digits.Length < 7)
        {
            return value;
        }

        var visibleStart = Math.Min(2, digits.Length);
        var visibleEnd = Math.Min(2, digits.Length - visibleStart);
        return digits[..visibleStart] + new string('*', digits.Length - visibleStart - visibleEnd) +
               digits[(digits.Length - visibleEnd)..];
    }
}
