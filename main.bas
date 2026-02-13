' Toggle Server GUI Application - By Eric Sebasta (Gemini Helped)
' A simple GTK-based GUI to toggle Apache and MySQL services and read and reset logs and configure mods.
' ======================================================================================================

#include once "declares.bas"
#include once "globals.bas"
#include once "logs.bas"
#include once "notifications.bas"
#include once "config_editor.bas"
#include once "mods_manager.bas"
#include once "version.bi"

' CALLBACK FOR WINDOW DESTRUCTION
Sub on_destroy cdecl (Byval widget As GtkWidget Ptr, Byval user_data As gpointer)
	gtk_main_quit()
End Sub

' CALLBACK FOR WINDOW DELETION REQUEST
Function on_delete_event cdecl (Byval widget As GtkWidget Ptr, Byval event As GdkEvent Ptr, Byval user_data As gpointer) As gboolean
	' Check status (0 = active)
	Dim As Integer apache_running = (Exec("systemctl", "is-active --quiet apache2") = 0)
	Dim As Integer mysql_running = (Exec("systemctl", "is-active --quiet mysql") = 0)

	If apache_running Or mysql_running Then
		Dim As GtkWidget Ptr dialog
		dialog = gtk_message_dialog_new(GTK_WINDOW(widget), _
										GTK_DIALOG_MODAL, _
										GTK_MESSAGE_QUESTION, _
										GTK_BUTTONS_YES_NO, _
										"Servers are still running.")
		
		gtk_message_dialog_format_secondary_text(GTK_MESSAGE_DIALOG(dialog), _
												 "Shut down services?")
		
		gtk_dialog_set_default_response(GTK_DIALOG(dialog), GTK_RESPONSE_YES)
		
		Dim As Long response = gtk_dialog_run(GTK_DIALOG(dialog))
		gtk_widget_destroy(dialog)
		
		If response = GTK_RESPONSE_YES Then
			' Stop servers
			ensure_root()
			If apache_running Then Shell("systemctl stop apache2")
			If mysql_running Then Shell("systemctl stop mysql")
		End If
	End If

	Return FALSE ' Propagate event (close)
End Function

' TIMER CALLBACK TO UPDATE STATUS LABEL
Function update_status_label cdecl (Byval user_data As gpointer) As gboolean
	Dim As String apache_status_str = "Off"
	Dim As String mysql_status_str = "Off"
	Dim As String final_status_str
	
	' Static variables to track previous state (-1 = unknown/init)
	Static As Integer prev_apache = -1
	Static As Integer prev_mysql = -1
	
	Dim As Integer curr_apache = 0
	Dim As Integer curr_mysql = 0

	' CHECK APACHE STATUS - SYSTEMCTL RETURNS 0 ON SUCCESS (ACTIVE)
	If Exec("systemctl", "is-active --quiet apache2") = 0 Then
		apache_status_str = "On"
		curr_apache = 1
	End If

	' CHECK MYSQL STATUS - SYSTEMCTL RETURNS 0 ON SUCCESS (ACTIVE)
	If Exec("systemctl", "is-active --quiet mysql") = 0 Then
		mysql_status_str = "On"
		curr_mysql = 1
	End If

	' Update previous state
	prev_apache = curr_apache
	prev_mysql = curr_mysql

	' Note: We only track Apache for the sound demo to avoid double sounds if both toggle
	' You can add logic for MySQL specific sounds if desired.

	' BUILD THE FINAL STRING AND UPDATE THE LABEL
	Dim As String color_apache = IIf(curr_apache = 1, "green", "red")
	Dim As String color_mysql = IIf(curr_mysql = 1, "green", "red")

	final_status_str = "<span font='22' foreground='#333333'>Apache [<span foreground='" + color_apache + "'>" + apache_status_str + "</span>] MySQL [<span foreground='" + color_mysql + "'>" + mysql_status_str + "</span>]</span>"
	gtk_label_set_markup(GTK_LABEL(lbl_status), final_status_str)

	' RETURN TRUE TO KEEP THE TIMER RUNNING
	Return TRUE
End Function

' HELPER TO ENSURE ROOT PRIVILEGES
Sub ensure_root()
	If geteuid() <> 0 Then
		Dim As ZString * PATH_MAX real_path
		Dim As String exe_path = Command(0)
		
		' GET XAUTHORITY OR FALLBACK TO HOME
		Dim As String xauth = Environ("XAUTHORITY")
		If Len(xauth) = 0 Then
			xauth = Environ("HOME") + "/.Xauthority"
		End If

		' Pass essential environment variables for GUI and notifications to work as root
		Dim As String run_args = "env DISPLAY=" + Environ("DISPLAY") + " XAUTHORITY=" + xauth + " "
		
		' This is critical for notify-send to find the user's D-Bus session
		Dim As String dbus_addr = Environ("DBUS_SESSION_BUS_ADDRESS")
		If Len(dbus_addr) > 0 Then
			run_args += "DBUS_SESSION_BUS_ADDRESS=" + dbus_addr + " "
		End If

		' Pass XDG_RUNTIME_DIR as well, often needed for socket access
		Dim As String xdg_runtime = Environ("XDG_RUNTIME_DIR")
		If Len(xdg_runtime) > 0 Then
			run_args += "XDG_RUNTIME_DIR=" + xdg_runtime + " "
		End If

		If realpath(StrPtr(exe_path), @real_path) <> 0 Then
			Run "pkexec", run_args + """" + real_path + """"
		Else
			Run "pkexec", run_args + """" + exe_path + """"
		End If
		' IF RUN FAILS
		LogDebug("Error: Failed to elevate privileges via pkexec.")
		SendNotification("Error", "Failed to elevate privileges.", 1)
		End 1
	End If
End Sub

' HELPER SUB TO TOGGLE A SINGLE SERVICE
Sub toggle_single_service(Byval service_name As const ZString Ptr)
	ensure_root()
	Dim As String s_name = *service_name

	' CHECK STATUS
	If Exec("systemctl", "is-active --quiet " + *service_name) = 0 Then
		' IS RUNNING, SO STOP IT
		Shell("systemctl stop " + *service_name)
		SendNotification(s_name, "Service stopped")
	Else
		' IS STOPPED, SO START IT
		Shell("systemctl start " + *service_name)
		SendNotification(s_name, "Service started")
	End If
End Sub

' =========>> CALLBACK FOR TOGGLING APACHE
Sub on_toggle_apache cdecl (Byval widget As GtkWidget Ptr, Byval user_data As gpointer)
	toggle_single_service("apache2")
End Sub

' =========>> CALLBACK FOR TOGGLING DATABASE
Sub on_toggle_db cdecl (Byval widget As GtkWidget Ptr, Byval user_data As gpointer)
	toggle_single_service("mysql")
End Sub

' =========>> CALLBACK FOR TOGGLING ENTIRE SERVER STACK
Sub on_toggle_server cdecl (Byval widget As GtkWidget Ptr, Byval user_data As gpointer)
	ensure_root()
	Dim As Integer apache_running = Exec("systemctl", "is-active --quiet apache2")
	Dim As Integer mysql_running = Exec("systemctl", "is-active --quiet mysql")

	' IF EITHER IS RUNNING, STOP BOTH. OTHERWISE START BOTH.
	If (apache_running = 0) Or (mysql_running = 0) Then
		Shell("systemctl stop apache2 mysql")
		SendNotification("LAMP Stack", "All services stopped")
	Else
		Shell("systemctl start apache2 mysql")
		SendNotification("LAMP Stack", "All services started")
	End If
End Sub

Sub main()
	' ENSURE ROOT AT LAUNCH - Do this before anything else!
	ensure_root()

	' DEBUG: Print environment to verify values passed to root
	LogDebug("Debug: DISPLAY=[" + Environ("DISPLAY") + "] XAUTHORITY=[" + Environ("XAUTHORITY") + "] DBUS=[" + Environ("DBUS_SESSION_BUS_ADDRESS") + "]")

	' Initialize GTK
	gtk_init(NULL, NULL)

	' DECLARE LOCAL WIDGETS
	Dim As GtkWidget Ptr vbox_main, hbox_frames, frame_status, vbox_status
	Dim As GtkWidget Ptr btn_toggle_server, btn_toggle_apache, btn_toggle_db
	Dim As GtkWidget Ptr frame_config, vbox_config, btn_edit_apache, btn_edit_mysql, btn_mods
	Dim As GtkWidget Ptr frame_logs, vbox_logs, hbox_logs_read, btn_read_apache, btn_read_mysql
	Dim As GtkWidget Ptr hbox_logs_reset, btn_reset_apache, btn_reset_mysql

	' Clear app log on start
	clear_app_log()

	' Create Main Window
	win = gtk_window_new(GTK_WINDOW_TOPLEVEL)
	gtk_window_set_title(GTK_WINDOW(win), "Toggle LAMP")
	gtk_window_set_default_size(GTK_WINDOW(win), 350, 360) 'Windoww size width x height
	gtk_window_set_resizable(GTK_WINDOW(win), FALSE)
	gtk_container_set_border_width(GTK_CONTAINER(win), 10)
	g_signal_connect(G_OBJECT(win), "destroy", G_CALLBACK(@on_destroy), NULL)
	g_signal_connect(G_OBJECT(win), "delete-event", G_CALLBACK(@on_delete_event), NULL)

	' Main Vertical Box
	vbox_main = gtk_box_new(GTK_ORIENTATION_VERTICAL, 10)
	gtk_container_add(GTK_CONTAINER(win), vbox_main)

	' Horizontal Box for Status and Configure Frames
	hbox_frames = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10)
	gtk_box_pack_start(GTK_BOX(vbox_main), hbox_frames, FALSE, FALSE, 0)

	' --- Status Frame ---
	frame_status = gtk_frame_new("Server")
	gtk_box_pack_start(GTK_BOX(hbox_frames), frame_status, TRUE, TRUE, 0)

	vbox_status = gtk_box_new(GTK_ORIENTATION_VERTICAL, 5)
	gtk_container_set_border_width(GTK_CONTAINER(vbox_status), 10)
	gtk_container_add(GTK_CONTAINER(frame_status), vbox_status)

	btn_toggle_server = gtk_button_new_with_label("Toggle Server")
	gtk_box_pack_start(GTK_BOX(vbox_status), btn_toggle_server, FALSE, FALSE, 5)
	g_signal_connect(G_OBJECT(btn_toggle_server), "clicked", G_CALLBACK(@on_toggle_server), NULL)

	btn_toggle_apache = gtk_button_new_with_label("Toggle Apache")
	gtk_box_pack_start(GTK_BOX(vbox_status), btn_toggle_apache, FALSE, FALSE, 5)
	g_signal_connect(G_OBJECT(btn_toggle_apache), "clicked", G_CALLBACK(@on_toggle_apache), NULL)

	btn_toggle_db = gtk_button_new_with_label("Toggle Database")
	gtk_box_pack_start(GTK_BOX(vbox_status), btn_toggle_db, FALSE, FALSE, 5)
	g_signal_connect(G_OBJECT(btn_toggle_db), "clicked", G_CALLBACK(@on_toggle_db), NULL)

	' --- Configure Frame ---
	frame_config = gtk_frame_new("Configure")
	gtk_box_pack_start(GTK_BOX(hbox_frames), frame_config, TRUE, TRUE, 0)

	vbox_config = gtk_box_new(GTK_ORIENTATION_VERTICAL, 5)
	gtk_container_set_border_width(GTK_CONTAINER(vbox_config), 10)
	gtk_container_add(GTK_CONTAINER(frame_config), vbox_config)

	btn_edit_apache = gtk_button_new_with_label("Edit Apache Config")
	gtk_box_pack_start(GTK_BOX(vbox_config), btn_edit_apache, FALSE, FALSE, 5)
	g_signal_connect(G_OBJECT(btn_edit_apache), "clicked", G_CALLBACK(@OnEditApache), NULL)

	btn_edit_mysql = gtk_button_new_with_label("Edit MySQL Config")
	gtk_box_pack_start(GTK_BOX(vbox_config), btn_edit_mysql, FALSE, FALSE, 5)
	g_signal_connect(G_OBJECT(btn_edit_mysql), "clicked", G_CALLBACK(@OnEditMySQL), NULL)

	btn_mods = gtk_button_new_with_label("Enable/Disable Mods")
	gtk_box_pack_start(GTK_BOX(vbox_config), btn_mods, FALSE, FALSE, 5)
	g_signal_connect(G_OBJECT(btn_mods), "clicked", G_CALLBACK(@OnModsManager), NULL)

	' --- Logs Frame ---
	frame_logs = gtk_frame_new("Logs")
	gtk_box_pack_start(GTK_BOX(vbox_main), frame_logs, FALSE, FALSE, 0)

	vbox_logs = gtk_box_new(GTK_ORIENTATION_VERTICAL, 5)
	gtk_container_set_border_width(GTK_CONTAINER(vbox_logs), 10)
	gtk_container_add(GTK_CONTAINER(frame_logs), vbox_logs)

	' Row 1: Read
	hbox_logs_read = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 5)
	gtk_box_pack_start(GTK_BOX(vbox_logs), hbox_logs_read, FALSE, FALSE, 0)

	btn_read_apache = gtk_button_new_with_label("Read Apache Logs")
	gtk_box_pack_start(GTK_BOX(hbox_logs_read), btn_read_apache, TRUE, TRUE, 0)
	g_signal_connect(G_OBJECT(btn_read_apache), "clicked", G_CALLBACK(@on_read_apache), NULL)

	btn_read_mysql = gtk_button_new_with_label("Read MySQL Logs")
	gtk_box_pack_start(GTK_BOX(hbox_logs_read), btn_read_mysql, TRUE, TRUE, 0)
	g_signal_connect(G_OBJECT(btn_read_mysql), "clicked", G_CALLBACK(@on_read_mysql), NULL)

	' Row 2: Reset
	hbox_logs_reset = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 5)
	gtk_box_pack_start(GTK_BOX(vbox_logs), hbox_logs_reset, FALSE, FALSE, 0)

	btn_reset_apache = gtk_button_new_with_label("Reset Apache Logs")
	gtk_box_pack_start(GTK_BOX(hbox_logs_reset), btn_reset_apache, TRUE, TRUE, 0)
	g_signal_connect(G_OBJECT(btn_reset_apache), "clicked", G_CALLBACK(@on_reset_apache), NULL)

	btn_reset_mysql = gtk_button_new_with_label("Reset MySQL Logs")
	gtk_box_pack_start(GTK_BOX(hbox_logs_reset), btn_reset_mysql, TRUE, TRUE, 0)
	g_signal_connect(G_OBJECT(btn_reset_mysql), "clicked", G_CALLBACK(@on_reset_mysql), NULL)

	' --- COPYRIGHT LABEL ---
	Dim As GtkWidget Ptr lbl_copyright
	lbl_copyright = gtk_label_new("Toggle-Server " & Trim(Str(VERSIONNUMBER)) & " FreeBASIC" & Chr(10) & "Copyright (C) 2026 Eric Sebasta")
	gtk_label_set_justify(GTK_LABEL(lbl_copyright), GTK_JUSTIFY_CENTER)
	gtk_box_pack_start(GTK_BOX(vbox_main), lbl_copyright, FALSE, FALSE, 5)

	' --- STATUS LABEL ---
	lbl_status = gtk_label_new("Checking status...")
	gtk_widget_set_name(lbl_status, "lbl_status")
	Dim As GtkCssProvider Ptr css_prov = gtk_css_provider_new()
	gtk_css_provider_load_from_data(css_prov, "#lbl_status { background-color: #D3D3D3; }", -1, NULL)
	gtk_style_context_add_provider(gtk_widget_get_style_context(lbl_status), GTK_STYLE_PROVIDER(css_prov), 600)

	gtk_box_pack_start(GTK_BOX(vbox_main), lbl_status, FALSE, FALSE, 0)

	' SET UP TIMER TO PERIODICALLY UPDATE THE STATUS
	g_timeout_add(500, @update_status_label, NULL)


	' Show all widgets
	gtk_widget_show_all(win)

	' Start GTK main loop
	gtk_main()
End Sub

main()