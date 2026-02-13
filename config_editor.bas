' config_editor.bas
' Configuration Editor for Apache and MySQL
' Includes validation and backup functionality

#include once "gtk/gtk.bi"
#include once "crt/unistd.bi"
#include once "crt/stdio.bi"

' Alias access to c_access to avoid conflict
Extern "C"
	Declare Function c_access Alias "access" (ByVal path As Const ZString Ptr, ByVal mode As Long) As Long
End Extern

#ifndef F_OK
Const F_OK = 0
#endif

Type EditorData
	window As GtkWidget Ptr
	text_view As GtkWidget Ptr
	search_entry As GtkWidget Ptr
	file_path As String
	service_name As String
	validation_cmd As String
	validation_args As String
End Type

' Helper to save file
Function save_file(ByVal filename As String, ByVal content As String) As Integer
	Dim As Integer f = FreeFile
	If Open(filename For Output As #f) <> 0 Then Return 0
	Print #f, content;
	Close #f
	Return 1
End Function

' Helper to read file
Function read_file_content(ByVal filename As String) As String
	Dim As Integer f = FreeFile
	Dim As String txt, line_str
	If Open(filename For Input As #f) <> 0 Then Return ""
	While Not Eof(f)
		Line Input #f, line_str
		txt += line_str + Chr(10)
	Wend
	Close #f
	Return txt
End Function

' Callback for Save
Sub on_save_config cdecl (ByVal btn As GtkWidget Ptr, ByVal user_data As gpointer)
	Dim As EditorData Ptr ed_data = CPtr(EditorData Ptr, user_data)
	Dim As GtkTextBuffer Ptr buffer = gtk_text_view_get_buffer(GTK_TEXT_VIEW(ed_data->text_view))
	Dim As GtkTextIter start_iter, end_iter
	Dim As String content
	Dim As ZString Ptr text_ptr
	
	gtk_text_buffer_get_start_iter(buffer, @start_iter)
	gtk_text_buffer_get_end_iter(buffer, @end_iter)
	text_ptr = gtk_text_buffer_get_text(buffer, @start_iter, @end_iter, FALSE)
	content = *text_ptr
	
	' Backup
	Shell("cp " + ed_data->file_path + " " + ed_data->file_path + ".bak")
	
	' Save
	If save_file(ed_data->file_path, content) = 0 Then
		Dim As GtkWidget Ptr dialog = gtk_message_dialog_new(GTK_WINDOW(ed_data->window), GTK_DIALOG_MODAL, GTK_MESSAGE_ERROR, GTK_BUTTONS_OK, "Failed to save file.")
		gtk_dialog_run(GTK_DIALOG(dialog))
		gtk_widget_destroy(dialog)
		Return
	End If
	
	' Validate
	If Len(ed_data->validation_cmd) > 0 Then
		Dim As String cmd = ed_data->validation_cmd + " " + ed_data->validation_args + " > /tmp/config_check.log 2>&1"
		If Shell(cmd) <> 0 Then
			' Validation failed
			Dim As String err_log = read_file_content("/tmp/config_check.log")
			Dim As GtkWidget Ptr dialog = gtk_message_dialog_new(GTK_WINDOW(ed_data->window), GTK_DIALOG_MODAL, GTK_MESSAGE_ERROR, GTK_BUTTONS_OK, "Configuration Invalid!")
			gtk_message_dialog_format_secondary_text(GTK_MESSAGE_DIALOG(dialog), "Saved, but validation failed:" & Chr(10) & err_log)
			gtk_dialog_run(GTK_DIALOG(dialog))
			gtk_widget_destroy(dialog)
		Else
			' Success
			 Dim As GtkWidget Ptr dialog = gtk_message_dialog_new(GTK_WINDOW(ed_data->window), GTK_DIALOG_MODAL, GTK_MESSAGE_INFO, GTK_BUTTONS_OK, "Saved and Validated Successfully.")
			gtk_dialog_run(GTK_DIALOG(dialog))
			gtk_widget_destroy(dialog)
			gtk_widget_destroy(ed_data->window)
		End If
	Else
		gtk_widget_destroy(ed_data->window)
	End If
End Sub

' Callback for Cancel
Sub on_cancel_config cdecl (ByVal btn As GtkWidget Ptr, ByVal user_data As gpointer)
	Dim As EditorData Ptr ed_data = CPtr(EditorData Ptr, user_data)
	gtk_widget_destroy(ed_data->window)
End Sub

' Callback for Find
Sub on_find_text cdecl (ByVal btn As GtkWidget Ptr, ByVal user_data As gpointer)
	Dim As EditorData Ptr ed_data = CPtr(EditorData Ptr, user_data)
	Dim As Const gchar Ptr search_text = gtk_entry_get_text(GTK_ENTRY(ed_data->search_entry))
	Dim As GtkTextBuffer Ptr buffer = gtk_text_view_get_buffer(GTK_TEXT_VIEW(ed_data->text_view))
	Dim As GtkTextIter start_iter, match_start, match_end
	Dim As GtkTextMark Ptr last_pos_mark = gtk_text_buffer_get_mark(buffer, "last_search_pos")
	
	If last_pos_mark <> NULL Then
		gtk_text_buffer_get_iter_at_mark(buffer, @start_iter, last_pos_mark)
	Else
		gtk_text_buffer_get_start_iter(buffer, @start_iter)
	End If
	
	If gtk_text_iter_forward_search(@start_iter, search_text, 0, @match_start, @match_end, NULL) Then
		gtk_text_buffer_select_range(buffer, @match_start, @match_end)
		gtk_text_view_scroll_to_iter(GTK_TEXT_VIEW(ed_data->text_view), @match_start, 0.0, FALSE, 0, 0)
		gtk_text_buffer_create_mark(buffer, "last_search_pos", @match_end, FALSE)
	Else
		' Wrap around
		gtk_text_buffer_get_start_iter(buffer, @start_iter)
		If gtk_text_iter_forward_search(@start_iter, search_text, 0, @match_start, @match_end, NULL) Then
			gtk_text_buffer_select_range(buffer, @match_start, @match_end)
			gtk_text_view_scroll_to_iter(GTK_TEXT_VIEW(ed_data->text_view), @match_start, 0.0, FALSE, 0, 0)
			gtk_text_buffer_create_mark(buffer, "last_search_pos", @match_end, FALSE)
		End If
	End If
End Sub

Sub open_config_editor(Byval file_path As Const ZString Ptr, Byval service_name As Const ZString Ptr, Byval validation_cmd As Const ZString Ptr, Byval validation_args As Const ZString Ptr)
	Dim As EditorData Ptr ed_data = New EditorData
	ed_data->file_path = *file_path
	ed_data->service_name = *service_name
	ed_data->validation_cmd = *validation_cmd
	ed_data->validation_args = *validation_args
	
	ed_data->window = gtk_window_new(GTK_WINDOW_TOPLEVEL)
	gtk_window_set_title(GTK_WINDOW(ed_data->window), "Edit " + *service_name + " Config")
	gtk_window_set_default_size(GTK_WINDOW(ed_data->window), 600, 500)
	gtk_window_set_position(GTK_WINDOW(ed_data->window), GTK_WIN_POS_CENTER)
	gtk_window_set_modal(GTK_WINDOW(ed_data->window), TRUE)
	
	Dim As GtkWidget Ptr vbox = gtk_box_new(GTK_ORIENTATION_VERTICAL, 5)
	gtk_container_add(GTK_CONTAINER(ed_data->window), vbox)
	
	' Toolbar
	Dim As GtkWidget Ptr hbox_tool = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 5)
	gtk_box_pack_start(GTK_BOX(vbox), hbox_tool, FALSE, FALSE, 5)
	
	Dim As GtkWidget Ptr lbl_file = gtk_label_new(NULL)
	gtk_label_set_markup(GTK_LABEL(lbl_file), "<b>" + *file_path + "</b>")
	gtk_box_pack_start(GTK_BOX(hbox_tool), lbl_file, FALSE, FALSE, 5)
	
	ed_data->search_entry = gtk_entry_new()
	gtk_box_pack_end(GTK_BOX(hbox_tool), ed_data->search_entry, FALSE, FALSE, 5)
	
	Dim As GtkWidget Ptr btn_find = gtk_button_new_from_icon_name("edit-find", GTK_ICON_SIZE_BUTTON)
	g_signal_connect(G_OBJECT(btn_find), "clicked", G_CALLBACK(@on_find_text), ed_data)
	gtk_box_pack_end(GTK_BOX(hbox_tool), btn_find, FALSE, FALSE, 5)
	
	' Text Area
	Dim As GtkWidget Ptr scroll = gtk_scrolled_window_new(NULL, NULL)
	gtk_box_pack_start(GTK_BOX(vbox), scroll, TRUE, TRUE, 0)
	
	ed_data->text_view = gtk_text_view_new()
	
	' Font styling
	gtk_widget_set_name(ed_data->text_view, "config_editor_view")
	Dim As GtkCssProvider Ptr css_prov_edit = gtk_css_provider_new()
	gtk_css_provider_load_from_data(css_prov_edit, "#config_editor_view { font-family: Monospace; font-size: 14pt; }", -1, NULL)
	gtk_style_context_add_provider(gtk_widget_get_style_context(ed_data->text_view), GTK_STYLE_PROVIDER(css_prov_edit), 600)
	
	gtk_container_add(GTK_CONTAINER(scroll), ed_data->text_view)
	
	' Load content
	Dim As String content = read_file_content(*file_path)
	Dim As GtkTextBuffer Ptr buffer = gtk_text_view_get_buffer(GTK_TEXT_VIEW(ed_data->text_view))
	gtk_text_buffer_set_text(buffer, StrPtr(content), -1)
	
	' Buttons
	Dim As GtkWidget Ptr hbox_btn = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 5)
	gtk_box_pack_end(GTK_BOX(vbox), hbox_btn, FALSE, FALSE, 5)
	
	Dim As GtkWidget Ptr btn_cancel = gtk_button_new_with_label("Cancel")
	g_signal_connect(G_OBJECT(btn_cancel), "clicked", G_CALLBACK(@on_cancel_config), ed_data)
	gtk_box_pack_end(GTK_BOX(hbox_btn), btn_cancel, FALSE, FALSE, 5)
	
	Dim As GtkWidget Ptr btn_save = gtk_button_new_with_label("Save & Validate")
	g_signal_connect(G_OBJECT(btn_save), "clicked", G_CALLBACK(@on_save_config), ed_data)
	gtk_box_pack_end(GTK_BOX(hbox_btn), btn_save, FALSE, FALSE, 5)
	
	gtk_widget_show_all(ed_data->window)
End Sub

Sub OnEditApache cdecl (Byval widget As GtkButton Ptr, Byval user_data As gpointer)
	open_config_editor("/etc/apache2/apache2.conf", "Apache", "apache2ctl", "configtest")
End Sub

Sub OnEditMySQL cdecl (Byval widget As GtkButton Ptr, Byval user_data As gpointer)
	If Exec("systemctl", "is-active --quiet mysql") = 0 Then
		Dim As GtkWidget Ptr dialog = gtk_message_dialog_new(NULL, GTK_DIALOG_MODAL, GTK_MESSAGE_ERROR, GTK_BUTTONS_OK, "Cannot edit MySQL config while service is running.")
		gtk_message_dialog_format_secondary_text(GTK_MESSAGE_DIALOG(dialog), "Please stop the MySQL service first.")
		gtk_dialog_run(GTK_DIALOG(dialog))
		gtk_widget_destroy(dialog)
		Exit Sub
	End If
	open_config_editor("/etc/mysql/mariadb.conf.d/50-server.cnf", "MySQL", "/usr/sbin/mysqld", "--validate-config --user=mysql")
End Sub