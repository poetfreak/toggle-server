' THIS FILE CONTAINS INCLUDES AND FUNCTION/SUB DECLARATIONS
#define __USE_GTK3__
#include once "gtk/gtk3.bi"
#include once "crt.bi" ' FOR SHELL COMMANDS
#include once "crt/unistd.bi" ' FOR GETEUID
#include once "crt/limits.bi" ' FOR PATH_MAX
#include once "crt/stdlib.bi" ' FOR REALPATH
#inclib "gtk-3"


' EXPLICIT DECLARATION FOR REALPATH
Declare Function realpath CDecl Alias "realpath" (ByVal path As Const ZString Ptr, ByVal resolved_path As ZString Ptr) As ZString Ptr

' CALLBACK FOR WINDOW DESTRUCTION
Declare Sub on_destroy cdecl (Byval widget As GtkWidget Ptr, Byval user_data As gpointer)

' CALLBACK FOR WINDOW DELETION REQUEST
Declare Function on_delete_event cdecl (Byval widget As GtkWidget Ptr, Byval event As GdkEvent Ptr, Byval user_data As gpointer) As gboolean

' TIMER CALLBACK TO UPDATE STATUS LABEL
Declare Function update_status_label cdecl (Byval user_data As gpointer) As gboolean

' HELPER FOR TOGGLING A SINGLE SERVICE
Declare Sub toggle_single_service(Byval service_name As const ZString Ptr)

' HELPER TO ENSURE ROOT PRIVILEGES
Declare Sub ensure_root()

' BUTTON CALLBACKS
Declare Sub on_toggle_server cdecl (Byval widget As GtkWidget Ptr, Byval user_data As gpointer)
Declare Sub on_toggle_apache cdecl (Byval widget As GtkWidget Ptr, Byval user_data As gpointer)
Declare Sub on_toggle_db cdecl (Byval widget As GtkWidget Ptr, Byval user_data As gpointer)
Declare Sub OnEditApache Cdecl(ByVal btn As GtkButton Ptr, ByVal user_data As gpointer)
Declare Sub OnEditMySQL Cdecl(ByVal btn As GtkButton Ptr, ByVal user_data As gpointer)
Declare Sub OnModsManager Cdecl(ByVal btn As GtkButton Ptr, ByVal user_data As gpointer)

' LOG CALLBACKS
Declare Sub on_read_apache cdecl (Byval widget As GtkWidget Ptr, Byval user_data As gpointer)
Declare Sub on_read_mysql cdecl (Byval widget As GtkWidget Ptr, Byval user_data As gpointer)
Declare Sub on_reset_apache cdecl (Byval widget As GtkWidget Ptr, Byval user_data As gpointer)
Declare Sub on_reset_mysql cdecl (Byval widget As GtkWidget Ptr, Byval user_data As gpointer)

' NOTIFICATIONS
Declare Sub SendNotification(ByRef title As String, ByRef msg As String, ByVal is_error As Integer = 0)