' NOTIFICATIONS.BAS
' HANDLES SYSTEM NOTIFICATIONS USING NOTIFY-SEND

' SUBROUTINE TO SEND DESKTOP NOTIFICATIONS
Sub SendNotification(ByRef title As String, ByRef msg As String, ByVal is_error As Integer = 0)
	Dim As String icon_flag = "-i info"

	If is_error Then
		icon_flag = "-i error"
	End If
	
	' Construct command: notify-send -i [icon] "Title" "Message"
	' We wrap title and message in quotes to handle spaces
	Dim As String cmd = "notify-send " + icon_flag + " """ + title + """ """ + msg + """"
	
	Shell cmd
End Sub