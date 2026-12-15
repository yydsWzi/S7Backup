using System;
using System.Collections.Generic;
using System.Globalization;
using System.Net.Sockets;
using System.Text;

public static partial class S7BackupLocalization
{
    public static string DescribeException(Exception error)
    {
        return DescribeException(null, error);
    }

    public static string DescribeException(string message, Exception error)
    {
        if (error == null)
        {
            return Translate(message) ?? string.Empty;
        }

        if (error.InnerException == null)
        {
            return string.IsNullOrWhiteSpace(message) ? DescribeLeaf(error) : Translate(message);
        }

        var details = new StringBuilder();
        var pending = new Stack<Exception>();
        var visited = new HashSet<Exception>();
        if (!string.IsNullOrWhiteSpace(message) &&
            !string.Equals(message, error.Message, StringComparison.Ordinal))
        {
            details.Append(Translate(message));
        }

        pending.Push(error);
        while (pending.Count != 0)
        {
            var current = pending.Pop();
            if (!visited.Add(current))
            {
                continue;
            }

            var aggregate = current as AggregateException;
            if (aggregate != null && aggregate.InnerExceptions.Count != 0)
            {
                for (int index = aggregate.InnerExceptions.Count - 1; index >= 0; index--)
                {
                    pending.Push(aggregate.InnerExceptions[index]);
                }
                continue;
            }

            if (details.Length != 0)
            {
                details.AppendLine();
            }
            details.Append(current.GetType().Name).Append(" — ").Append(DescribeLeaf(current));

            if (current.InnerException != null)
            {
                pending.Push(current.InnerException);
            }
        }

        return details.Length != 0 ? details.ToString() : Translate(error.Message);
    }

    private static string DescribeLeaf(Exception error)
    {
        var socket = error as SocketException;
        if (socket == null || CultureInfo.CurrentUICulture.TwoLetterISOLanguageName != "zh")
            return Translate(error.Message);
        string meaning;
        switch (socket.SocketErrorCode)
        {
            case SocketError.ConnectionRefused: meaning = "目标端拒绝连接"; break;
            case SocketError.TimedOut: meaning = "连接或通信超时"; break;
            case SocketError.HostUnreachable: meaning = "目标主机不可达"; break;
            case SocketError.NetworkUnreachable: meaning = "目标网络不可达"; break;
            case SocketError.ConnectionReset: meaning = "连接被对端重置"; break;
            case SocketError.HostNotFound: meaning = "找不到目标主机"; break;
            default: meaning = "网络通信错误"; break;
        }
        return meaning + "（Socket " + socket.NativeErrorCode.ToString(CultureInfo.InvariantCulture) +
            "）" + Environment.NewLine + error.Message;
    }

    public static string[] SplitLogFields(string record)
    {
        return record.Split(new[] { '\t' }, 7);
    }

    public static bool TryParseLogTimestamp(string timestamp, out DateTime result)
    {
        if (DateTime.TryParseExact(timestamp, "dd-MM-yyyy HH:mm:ss",
                                   CultureInfo.InvariantCulture, DateTimeStyles.None, out result))
        {
            return true;
        }

        return DateTime.TryParse(timestamp, out result);
    }
}
