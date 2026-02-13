' logs.bas - Log management module
' Handles reading and resetting of server logs, supporting both file-based and journald logging.

#include once "crt/unistd.bi"

' Helper to check if a file exists
Function log_file_exists(Byval filename As String) As Integer
	Dim As String res = Dir(filename)
	If Len(res) > 0 Then Return 1
	Return 0
End Function

' Callback to read Apache logs
Sub on_read_apache cdecl (Byval widget As GtkWidget Ptr, Byval user_data As gpointer)
	' Open in a terminal window
	Shell("x-terminal-emulator -e ""tail -f /var/log/apache2/error.log""")
End Sub

' Callback to reset Apache logs
Sub on_reset_apache cdecl (Byval widget As GtkWidget Ptr, Byval user_data As gpointer)
	ensure_root()
	Shell("truncate -s 0 /var/log/apache2/error.log")
	SendNotification("Apache", "Error logs cleared")
End Sub

' Callback to read MySQL logs
Sub on_read_mysql cdecl (Byval widget As GtkWidget Ptr, Byval user_data As gpointer)
	Dim As String mysql_log = "/var/log/mysql/error.log"
	
	If log_file_exists(mysql_log) Then
		Shell("x-terminal-emulator -e ""tail -f " + mysql_log + """")
	Else
		' Fallback to journalctl for newer Debian/systemd systems
		Shell("x-terminal-emulator -e ""journalctl -u mysql -u mariadb -f""")
	End If
End Sub

' Callback to reset MySQL logs
Sub on_reset_mysql cdecl (Byval widget As GtkWidget Ptr, Byval user_data As gpointer)
	ensure_root()
	Dim As String mysql_log = "/var/log/mysql/error.log"
	
	If log_file_exists(mysql_log) Then
		Shell("truncate -s 0 " + mysql_log)
		SendNotification("MySQL", "File logs cleared")
	Else
		' Clear journal logs (Note: This vacuums system logs)
		Shell("journalctl --rotate")
		Shell("journalctl --vacuum-time=1s")
		SendNotification("MySQL", "Journal logs cleared")
	End If
End Sub

' Clear the application internal error log
Sub clear_app_log()
	Dim As String app_log = "/var/log/toggle-server-error.log"
	If log_file_exists(app_log) Then
		unlink(app_log)
	End If
End Sub