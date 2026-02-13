' audio.bas - MP3 Playback using libmpg123 (decoding) and libao (output)

#inclib "mpg123"
#inclib "ao"

' --- LIBMPG123 DECLARATIONS ---
Const MPG123_OK = 0
Const MPG123_DONE = -12
Const MPG123_ENC_SIGNED_16 = &h0D0
Const MPG123_STEREO = 2

Extern "C"
	Declare Function mpg123_init() As Long
	Declare Function mpg123_new(ByVal decoder As ZString Ptr, ByVal error As Long Ptr) As Any Ptr
	Declare Function mpg123_open(ByVal mh As Any Ptr, ByVal path As ZString Ptr) As Long
	Declare Function mpg123_format_none(ByVal mh As Any Ptr) As Long
	Declare Function mpg123_format(ByVal mh As Any Ptr, ByVal rate As Integer, ByVal channels As Long, ByVal encodings As Long) As Long
	Declare Function mpg123_read(ByVal mh As Any Ptr, ByVal outmemory As Any Ptr, ByVal outmemsize As UInteger, ByVal done As UInteger Ptr) As Long
	Declare Function mpg123_close(ByVal mh As Any Ptr) As Long
	Declare Sub mpg123_delete(ByVal mh As Any Ptr)
	Declare Sub mpg123_exit()
End Extern

' --- LIBAO DECLARATIONS ---
Const AO_FMT_NATIVE = 4

Type ao_sample_format
	bits As Long
	rate As Long
	channels As Long
	byte_format As Long
	matrix As ZString Ptr
End Type

Type ao_info
	type As Long
	name As ZString Ptr
	short_name As ZString Ptr
	author As ZString Ptr
	comment As ZString Ptr
	preferred_byte_format As Long
	priority As Long
	options As ZString Ptr Ptr
	option_count As Long
End Type

Extern "C"
	Declare Sub ao_initialize()
	Declare Function ao_default_driver_id() As Long
	Declare Function ao_driver_info(ByVal driver_id As Long) As ao_info Ptr
	Declare Function ao_open_live(ByVal driver_id As Long, ByVal format As Any Ptr, ByVal option As Any Ptr) As Any Ptr
	Declare Function ao_play(ByVal device As Any Ptr, ByVal output_samples As Any Ptr, ByVal num_bytes As ULong) As Long
	Declare Function ao_close(ByVal device As Any Ptr) As Long
	Declare Sub ao_shutdown()
	Declare Function ao_driver_id(ByVal short_name As ZString Ptr) As Long
End Extern

' --- SYSTEM DECLARATIONS ---
Extern "C"
	Declare Function check_file_access Alias "access" (ByVal path As Const ZString Ptr, ByVal mode As Long) As Long
End Extern

' --- GLOBALS ---
Dim Shared As Long driver_pulse = -1
Dim Shared As Long driver_alsa = -1
Dim Shared As Long driver_default = -1

' Initialize Audio Libraries
Sub init_audio()
	If mpg123_init() <> MPG123_OK Then log_app_error("Error: mpg123_init failed")
	ao_initialize()
	
	' Cache driver IDs for fallback logic
	driver_pulse = ao_driver_id("pulse")
	driver_alsa = ao_driver_id("alsa")
	driver_default = ao_default_driver_id()
	
	log_app_error("Audio Init: PulseID=" & driver_pulse & " AlsaID=" & driver_alsa & " DefaultID=" & driver_default)
End Sub

' Cleanup Audio Libraries
Sub cleanup_audio()
	ao_shutdown()
	mpg123_exit()
End Sub

' Internal Procedure for Playing MP3 (Synchronous)
Sub playmp3_internal(ByVal v_filename As Any Ptr)
	If v_filename = 0 Then
		log_app_error("Thread: Null filename pointer passed")
		Exit Sub
	End If
	
	Dim As ZString Ptr filename = Cast(ZString Ptr, v_filename)
	Dim As Any Ptr mh
	Dim As Any Ptr dev
	Dim As Integer err_code
	Dim As UInteger done
	Dim As UByte buffer(0 To 32768)
	Dim As ao_sample_format format
	
	' Check if file exists to prevent potential segfaults in library
	log_app_error("Thread: Checking access for " & *filename)
	If check_file_access(*filename, 0) <> 0 Then
		log_app_error("Error: MP3 file missing: " & *filename)
		Deallocate(filename)
		Exit Sub
	End If

	log_app_error("Thread: mpg123_new")
	' Initialize mpg123 handle
	mh = mpg123_new(NULL, NULL)
	If mh = 0 Then 
		Deallocate(filename)
		Exit Sub
	End If

	' Open file
	log_app_error("Thread: mpg123_open")
	If mpg123_open(mh, *filename) <> MPG123_OK Then
		log_app_error("Error: Could not open MP3: " & *filename)
		mpg123_delete(mh)
		Deallocate(filename)
		Exit Sub
	End If

	' Force output format to 44.1kHz, Stereo, 16-bit Signed
	' This simplifies libao setup and ensures compatibility
	log_app_error("Thread: mpg123_format_none")
	mpg123_format_none(mh)
	log_app_error("Thread: mpg123_format")
	mpg123_format(mh, Cast(Integer, 44100), Cast(Long, MPG123_STEREO), Cast(Long, MPG123_ENC_SIGNED_16))

	' Setup libao format
	format.bits = 16
	format.channels = 2
	format.rate = 44100
	format.byte_format = AO_FMT_NATIVE
	format.matrix = 0

	' Open audio device
	log_app_error("Thread: ao_open_live")
	
	' Strategy: Try Pulse -> ALSA -> Default
	If driver_pulse >= 0 Then
		dev = ao_open_live(driver_pulse, @format, NULL)
		If dev = 0 Then log_app_error("Warning: PulseAudio open failed.")
	End If
	
	If dev = 0 And driver_alsa >= 0 Then
		dev = ao_open_live(driver_alsa, @format, NULL)
		If dev = 0 Then log_app_error("Warning: ALSA open failed.")
	End If
	
	If dev = 0 Then
		dev = ao_open_live(driver_default, @format, NULL)
	End If
	
	If dev = 0 Then
		log_app_error("Error: Could not open audio device (Tried Pulse, ALSA, Default).")
		mpg123_close(mh)
		mpg123_delete(mh)
		Deallocate(filename)
		Exit Sub
	End If

	' Decode and Play Loop
	log_app_error("Thread: Starting decode loop")
	Do
		err_code = mpg123_read(mh, @buffer(0), 32768, @done)
		If done > 0 Then
			ao_play(dev, @buffer(0), Cast(ULong, done))
		End If
	Loop While err_code = MPG123_OK

	log_app_error("Thread: Cleanup")
	' Cleanup
	ao_close(dev)
	mpg123_close(mh)
	mpg123_delete(mh)
	
	' Free the filename string allocated in playmp3
	Deallocate(filename)
End Sub

' Public Function to Play MP3
Sub playmp3(ByVal filename As String)
	' Allocate memory for filename to pass safely
	Dim As ZString Ptr f_ptr = Allocate(Len(filename) + 1)
	*f_ptr = filename
	
	log_app_error("Playing sound (sync): " & filename)
	' Call directly (Synchronous) to avoid threading crashes in root env
	playmp3_internal(f_ptr)
End Sub