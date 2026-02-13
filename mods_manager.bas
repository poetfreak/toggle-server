' mods_manager.bas
' Apache Modules Manager
' Provides a GUI to enable/disable Apache modules
' Note: This file is intended to be included in main.bas
' It relies on globals.bas for LogDebug and win

#include once "gtk/gtk.bi"
#include once "crt/unistd.bi"

' EXPLICITLY DECLARE ACCESS TO AVOID KEYWORD CONFLICT
Extern "C"
	Declare Function sys_access Alias "access" (ByVal path As Const ZString Ptr, ByVal mode As Long) As Long
End Extern

#ifndef F_OK
Const F_OK = 0
#endif

' Helper to check file existence without disrupting Dir()
Function ModIsEnabled(ByVal modName As String) As Boolean
	Dim As String path = "/etc/apache2/mods-enabled/" & modName & ".load"
	If sys_access(path, F_OK) = 0 Then
		Return TRUE
	Else
		Return FALSE
	End If
End Function

' Callback for mouse motion to handle cursor changes
Function OnModsMotion cdecl (ByVal widget As GtkWidget Ptr, ByVal event As GdkEventMotion Ptr, ByVal user_data As gpointer) As gboolean
	Dim As GtkTreePath Ptr path
	Dim As GtkTreeViewColumn Ptr col
	Dim As GtkTreeModel Ptr model
	Dim As GtkTreeIter iter
	Dim As gboolean is_activatable
	Dim As GdkWindow Ptr win_gdk = gtk_widget_get_window(widget)
	Dim As GdkDisplay Ptr display = gdk_window_get_display(win_gdk)
	Dim As GdkCursor Ptr cursor

	' Get path at mouse position
	If gtk_tree_view_get_path_at_pos(GTK_TREE_VIEW(widget), event->x, event->y, @path, @col, NULL, NULL) Then
		model = gtk_tree_view_get_model(GTK_TREE_VIEW(widget))
		If gtk_tree_model_get_iter(model, @iter, path) Then
			' Check column 2 (Activatable)
			gtk_tree_model_get(model, @iter, 2, @is_activatable, -1)
			
			If is_activatable = FALSE Then
				' Set pirate cursor (fallback to not-allowed if pirate theme missing)
				cursor = gdk_cursor_new_from_name(display, "pirate")
				If cursor = NULL Then cursor = gdk_cursor_new_from_name(display, "not-allowed")
				gdk_window_set_cursor(win_gdk, cursor)
				If cursor Then g_object_unref(cursor)
			Else
				gdk_window_set_cursor(win_gdk, NULL)
			End If
		End If
		gtk_tree_path_free(path)
	Else
		gdk_window_set_cursor(win_gdk, NULL)
	End If
	
	Return FALSE ' Propagate event
End Function

' Callback for checkbox toggle
Sub OnModToggled cdecl (ByVal cell As GtkCellRendererToggle Ptr, ByVal path_str As gchar Ptr, ByVal user_data As gpointer)
	' user_data is now the TreeView widget
	Dim As GtkTreeView Ptr tree = GTK_TREE_VIEW(user_data)
	Dim As GtkTreeModel Ptr model = gtk_tree_view_get_model(tree)
	Dim As GtkTreeIter iter
	Dim As gboolean current_val
	Dim As gchar Ptr mod_name_ptr
	Dim As String mod_name
	Dim As String cmd_toggle
	Dim As String cmd_undo
	Dim As gboolean new_val
	Dim As Integer ret_toggle, ret_test, ret_restart

	If gtk_tree_model_get_iter_from_string(model, @iter, path_str) Then
		gtk_tree_model_get(model, @iter, 0, @current_val, 1, @mod_name_ptr, -1)
		
		mod_name = *mod_name_ptr
		g_free(mod_name_ptr) ' FREE THE MEMORY ALLOCATED BY GTK
		
		' Determine commands
		If current_val Then
			' Currently enabled, so disable it
			cmd_toggle = "pkexec a2dismod " & mod_name & " >/dev/null 2>&1"
			cmd_undo = "pkexec a2enmod " & mod_name & " >/dev/null 2>&1"
			new_val = FALSE
			LogDebug("Disabling mod: " & mod_name)
		Else
			' Currently disabled, so enable it
			cmd_toggle = "pkexec a2enmod " & mod_name & " >/dev/null 2>&1"
			cmd_undo = "pkexec a2dismod " & mod_name & " >/dev/null 2>&1"
			new_val = TRUE
			LogDebug("Enabling mod: " & mod_name)
		End If
		
		' 1. Execute Toggle Command
		ret_toggle = Shell(cmd_toggle)
		If ret_toggle <> 0 Then
			LogDebug("Failed to execute toggle command for: " & mod_name)
			' =========>> NO NEED TO DO ANYTHING ELSE, THE FILE SYSTEM OP FAILED <<=======
			Return
		End If

		' 2. TEST THE NEW CONFIGURATION
		LogDebug("Testing Apache config...")
		ret_test = Shell("pkexec apache2ctl configtest >/dev/null 2>&1")

		If ret_test = 0 Then
			' 3. CONFIG OK, RESTART APACHE
			LogDebug("Config test OK. Restarting Apache...")
			ret_restart = Shell("pkexec systemctl restart apache2 >/dev/null 2>&1")
			If ret_restart = 0 Then
				' SUCCESS: UPDATE THE UI
				gtk_list_store_set(GTK_LIST_STORE(model), @iter, 0, new_val, -1)
				LogDebug("Apache restarted. Mod " & mod_name & " updated.")
			Else
				' RESTART FAILED EVEN WITH GOOD CONFIG. THIS IS UNUSUAL.
				LogDebug("Apache restart failed after successful config test! Reverting " & mod_name)
				Shell(cmd_undo)
				Dim As GtkWidget Ptr toplevel = gtk_widget_get_toplevel(GTK_WIDGET(tree))
				Dim As GtkWidget Ptr dialog = gtk_message_dialog_new(GTK_WINDOW(toplevel), GTK_DIALOG_MODAL, GTK_MESSAGE_ERROR, GTK_BUTTONS_OK, "Apache Restart Failed")
				gtk_message_dialog_format_secondary_text(GTK_MESSAGE_DIALOG(dialog), "Apache failed to restart even though the configuration was valid. The change has been reverted.")
				gtk_dialog_run(GTK_DIALOG(dialog))
				gtk_widget_destroy(dialog)
			End If
		Else
			' 4. CONFIG TEST FAILED, REVERT THE CHANGE
			LogDebug("Config test failed. Reverting change for " & mod_name)
			Shell(cmd_undo)
			
			' NOTIFY USER
			Dim As GtkWidget Ptr toplevel = gtk_widget_get_toplevel(GTK_WIDGET(tree))
			Dim As GtkWidget Ptr dialog = gtk_message_dialog_new(GTK_WINDOW(toplevel), GTK_DIALOG_MODAL, GTK_MESSAGE_ERROR, GTK_BUTTONS_OK, "Invalid Configuration")
			gtk_message_dialog_format_secondary_text(GTK_MESSAGE_DIALOG(dialog), "Enabling/disabling module '" & mod_name & "' created an invalid Apache configuration. The change has been reverted.")
			gtk_dialog_run(GTK_DIALOG(dialog))
			gtk_widget_destroy(dialog)
		End If
	End If
End Sub

' Helper to get module description
Function GetModDescription(ByVal modName As String) As String
	If Left(modName, 3) = "php" Then Return "PHP Scripting Language (Keep this!)"
	
	Select Case modName
		Case "access_compat": Return "Group authorizations based on host (old syntax)"
		Case "actions": Return "Execute CGI scripts based on media type or request method"
		Case "alias": Return "Mapping of different parts of host filesystem in document tree"
		Case "allowmethods": Return "Restrict HTTP methods"
		Case "auth_basic": Return "Basic authentication"
		Case "auth_digest": Return "User authentication using MD5 Digest Authentication"
		Case "auth_form": Return "Form-based authentication"
		Case "authn_anon": Return "Allows 'anonymous' user access to authenticated areas"
		Case "authn_core": Return "Core authentication capabilities"
		Case "authn_dbd": Return "User authentication using an SQL database"
		Case "authn_dbm": Return "User authentication using DBM files"
		Case "authn_file": Return "User authentication using text files"
		Case "authn_socache": Return "Manages a cache of authentication decisions"
		Case "authz_core": Return "Core authorization capabilities"
		Case "authz_dbd": Return "Group Authorization and Login using SQL"
		Case "authz_dbm": Return "Group authorization using DBM files"
		Case "authz_groupfile": Return "Group authorization using plaintext files"
		Case "authz_host": Return "Group authorizations based on host (name or IP)"
		Case "authz_owner": Return "Authorization based on file ownership"
		Case "authz_user": Return "User Authorization"
		Case "autoindex": Return "Generates directory indexes"
		Case "buffer": Return "Support for request buffering"
		Case "cache": Return "RFC 2616 compliant HTTP caching filter"
		Case "cache_disk": Return "Disk based storage module for the HTTP caching filter"
		Case "cache_socache": Return "Shared object cache-based storage module for the HTTP caching filter"
		Case "cgid": Return "Execution of CGI scripts using an external CGI daemon"
		Case "cgi": Return "Execution of CGI scripts"
		Case "charset_lite": Return "Specify character set translation or recoding"
		Case "data": Return "Convert response body into an RFC2397 data URL"
		Case "dav": Return "WebDAV functionality"
		Case "dav_fs": Return "WebDAV provider for the filesystem"
		Case "dav_lock": Return "Generic locking module for WebDAV"
		Case "dbd": Return "Manages SQL database connections"
		Case "deflate": Return "Compress content before it is delivered to the client"
		Case "dir": Return "Provides for 'trailing slash' redirects and serving directory index files"
		Case "dumpio": Return "Dumps all I/O to error log as desired"
		Case "echo": Return "A simple echo server to illustrate protocol modules"
		Case "env": Return "Modifies the environment which is passed to CGI scripts and SSI pages"
		Case "expires": Return "Generation of Expires and Cache-Control HTTP headers"
		Case "ext_filter": Return "Pass the response body through an external program before delivery"
		Case "file_cache": Return "Caches a static list of files in memory"
		Case "filter": Return "Context-sensitive smart filter configuration module"
		Case "headers": Return "Customization of HTTP request and response headers"
		Case "heartbeat": Return "Sends messages to a Heartbeat listener"
		Case "heartmonitor": Return "Centralized monitor for mod_heartbeat origin servers"
		Case "http2": Return "HTTP/2 support"
		Case "ident": Return "RFC 1413 ident lookups"
		Case "imagemap": Return "Server-side imagemap processing"
		Case "include": Return "Server-Side Includes"
		Case "info": Return "Provides a comprehensive overview of the server configuration"
		Case "lbmethod_bybusyness": Return "Pending Request Counting load balancer scheduler algorithm"
		Case "lbmethod_byrequests": Return "Request Counting load balancer scheduler algorithm"
		Case "lbmethod_bytraffic": Return "Weighted Traffic Counting load balancer scheduler algorithm"
		Case "lbmethod_heartbeat": Return "Heartbeat Traffic Counting load balancer scheduler algorithm"
		Case "ldap": Return "LDAP connection pooling and result caching services"
		Case "log_debug": Return "Configurable debug logging"
		Case "log_forensic": Return "Forensic logging of the requests made to the server"
		Case "logio": Return "Logging of input and output bytes per request"
		Case "lua": Return "Provides Lua hooks into various portions of the httpd request processing"
		Case "macro": Return "Define and use macros in configuration files"
		Case "md": Return "Supervises/renews SSL/TLS certificates via the ACME protocol (RFC 8555)"
		Case "mime": Return "Associates the requested filename's extensions with the file's behavior (handlers and filters) and content (mime-type, language, character set and encoding)"
		Case "mime_magic": Return "Determines the MIME type of a file by looking at a few bytes of its contents"
		Case "mpm_event": Return "Event-driven MPM"
		Case "mpm_prefork": Return "Implements a non-threaded, pre-forking web server"
		Case "mpm_worker": Return "Multi-Processing Module implementing a hybrid multi-threaded multi-process web server"
		Case "negotiation": Return "Provides for content negotiation"
		Case "proxy": Return "Multi-protocol proxy/gateway server"
		Case "proxy_ajp": Return "AJP support module for mod_proxy"
		Case "proxy_balancer": Return "mod_proxy extension for load balancing"
		Case "proxy_connect": Return "mod_proxy extension for CONNECT request handling"
		Case "proxy_express": Return "Dynamic mass reverse proxy extension for mod_proxy"
		Case "proxy_fcgi": Return "FastCGI support module for mod_proxy"
		Case "proxy_fdpass": Return "fdpass external process support module for mod_proxy"
		Case "proxy_ftp": Return "FTP support module for mod_proxy"
		Case "proxy_hcheck": Return "Dynamic health check of Balancer members (workers) for mod_proxy"
		Case "proxy_html": Return "Rewrite HTML links in to ensure they are addressable"
		Case "proxy_http": Return "HTTP support module for mod_proxy"
		Case "proxy_http2": Return "HTTP/2 support module for mod_proxy"
		Case "proxy_scgi": Return "SCGI gateway module for mod_proxy"
		Case "proxy_wstunnel": Return "Websockets support module for mod_proxy"
		Case "ratelimit": Return "Bandwidth Rate Limiting for Clients"
		Case "reflector": Return "Reflect a request body as a response via the output filter stack"
		Case "remoteip": Return "Replaces the original client IP address for the connection with the useragent IP address list presented by a proxy or a load balancer"
		Case "reqtimeout": Return "Set timeout and minimum data rate for receiving requests"
		Case "request": Return "Filters to handle and process request bodies"
		Case "rewrite": Return "Provides a rule-based rewriting engine to rewrite requested URLs on the fly"
		Case "sed": Return "Filter request and response bodies with sed"
		Case "session": Return "Session support"
		Case "session_cookie": Return "Cookie based session support"
		Case "session_crypto": Return "Session encryption support"
		Case "session_dbd": Return "DBD/SQL based session support"
		Case "setenvif": Return "Allows the setting of environment variables based on characteristics of the request"
		Case "slotmem_plain": Return "Slot-based shared memory provider"
		Case "slotmem_shm": Return "Slot-based shared memory provider"
		Case "socache_dbm": Return "DBM based shared object cache provider"
		Case "socache_memcache": Return "Memcache based shared object cache provider"
		Case "socache_redis": Return "Redis based shared object cache provider"
		Case "socache_shmcb": Return "shmcb based shared object cache provider"
		Case "speling": Return "Attempts to correct mistaken URLs"
		Case "ssl": Return "Strong cryptography using the Secure Sockets Layer (SSL) and Transport Layer Security (TLS) protocols"
		Case "status": Return "Provides information on server activity and performance"
		Case "substitute": Return "Perform search and replace operations on response bodies"
		Case "suexec": Return "Allows CGI scripts to run as a specified user and Group"
		Case "unique_id": Return "Provides an environment variable with a unique identifier for each request"
		Case "userdir": Return "User-specific directories"
		Case "usertrack": Return "Clickstream logging of user activity on a site"
		Case "version": Return "Version dependent configuration"
		Case "vhost_alias": Return "Dynamically configured mass virtual hosting"
		Case "watchdog": Return "Provides infrastructure for other modules to periodically run tasks"
		Case "xml2enc": Return "Enhanced charset/internationalisation support for libxml2-based filter modules"
		Case Else: Return "RTFM Error- Research it... ... ..."
	End Select
End Function

' Helper to identify critical modules that should not be disabled
Function IsCriticalMod(ByVal modName As String) As Boolean
	Select Case modName
		' =========>> THESE MODULES ARE FUNDAMENTAL AND DISABLING THEM WILL BREAK APACHE <<=======
		Case "core", "so", "watchdog", "unixd", "log_config", _
			 "mpm_event", "mpm_prefork", "mpm_worker", _
			 "authn_core", "authz_core", "authz_host", "setenvif", "dir", "mime"
			Return TRUE
		Case Else
			Return FALSE
	End Select
End Function

Sub ShowModsManager()
	Dim As GtkWidget Ptr mods_win
	Dim As GtkWidget Ptr scroll
	Dim As GtkWidget Ptr tree
	Dim As GtkListStore Ptr store
	Dim As GtkCellRenderer Ptr renderer_toggle
	Dim As GtkCellRenderer Ptr renderer_text
	Dim As GtkTreeViewColumn Ptr col
	Dim As GtkTreeIter iter
	
	Dim As String filename
	Dim As String mod_name
	Dim As String mod_desc
	Dim As Integer is_enabled
	Dim As Integer is_activatable
	
	mods_win = gtk_window_new(GTK_WINDOW_TOPLEVEL)
	gtk_window_set_title(GTK_WINDOW(mods_win), "Apache Modules")
	gtk_window_set_default_size(GTK_WINDOW(mods_win), 880, 600)
	gtk_window_set_position(GTK_WINDOW(mods_win), GTK_WIN_POS_CENTER)
	
	' win is global from globals.bas
	If win <> NULL Then
		gtk_window_set_transient_for(GTK_WINDOW(mods_win), GTK_WINDOW(win))
	End If
	gtk_window_set_modal(GTK_WINDOW(mods_win), TRUE)
	
	scroll = gtk_scrolled_window_new(NULL, NULL)
	gtk_container_add(GTK_CONTAINER(mods_win), scroll)
	
	' Model: 0=Enabled(Boolean), 1=Name(String), 2=Activatable(Boolean), 3=Description(String)
	store = gtk_list_store_new(4, G_TYPE_BOOLEAN, G_TYPE_STRING, G_TYPE_BOOLEAN, G_TYPE_STRING)
	
	' Populate
	' Iterate /etc/apache2/mods-available/
	filename = Dir("/etc/apache2/mods-available/*.load")
	Do While Len(filename) > 0
		mod_name = Left(filename, Len(filename) - 5) ' remove .load
		
		If ModIsEnabled(mod_name) Then
			is_enabled = TRUE
		Else
			is_enabled = FALSE
		End If
		
		If IsCriticalMod(mod_name) Then
			is_activatable = FALSE
		Else
			is_activatable = TRUE
		End If
		
		mod_desc = GetModDescription(mod_name)
		gtk_list_store_append(store, @iter)
		gtk_list_store_set(store, @iter, 0, is_enabled, 1, StrPtr(mod_name), 2, is_activatable, 3, StrPtr(mod_desc), -1)
		
		filename = Dir()
	Loop
	
	tree = gtk_tree_view_new_with_model(GTK_TREE_MODEL(store))
	g_object_unref(store)

	' Enable mouse motion events for cursor changes
	gtk_widget_add_events(tree, GDK_POINTER_MOTION_MASK)
	g_signal_connect(G_OBJECT(tree), "motion-notify-event", G_CALLBACK(@OnModsMotion), NULL)
	
	' Column 1: Name
	renderer_text = gtk_cell_renderer_text_new()
	col = gtk_tree_view_column_new_with_attributes("Module", renderer_text, "text", 1, NULL)
	gtk_tree_view_append_column(GTK_TREE_VIEW(tree), col)

	' Column 2: Checkbox
	renderer_toggle = gtk_cell_renderer_toggle_new()
	' Pass 'tree' as user_data to the callback so we can access model and toplevel window
	g_signal_connect(renderer_toggle, "toggled", G_CALLBACK(@OnModToggled), tree)
	' Map "active" to column 0, "activatable" to column 2
	col = gtk_tree_view_column_new_with_attributes("Enabled", renderer_toggle, "active", 0, "activatable", 2, NULL)
	gtk_tree_view_append_column(GTK_TREE_VIEW(tree), col)
	
	' Column 3: Description
	renderer_text = gtk_cell_renderer_text_new()
	col = gtk_tree_view_column_new_with_attributes("Description", renderer_text, "text", 3, NULL)
	gtk_tree_view_append_column(GTK_TREE_VIEW(tree), col)
	
	gtk_container_add(GTK_CONTAINER(scroll), tree)
	
	gtk_widget_show_all(mods_win)
End Sub

' Callback for the main menu button
Sub OnModsManager cdecl (ByVal btn As GtkButton Ptr, ByVal user_data As gpointer)
	ShowModsManager()
End Sub