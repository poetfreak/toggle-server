# Toggle Server

**Toggle Server** is a lightweight GUI application designed to simplify the management of a local LAMP (Linux, Apache, MySQL/MariaDB, PHP) stack. It provides a convenient dashboard to check the status of your web server and database, toggle them on and off, and manage their configurations without needing to remember terminal commands.

## Features

*   **Real-time Status:** Instantly see if Apache and MySQL are running or stopped.
*   **One-Click Toggling:** Start or stop Apache, MySQL, or both simultaneously.
*   **Configuration Editor:** Built-in editor for Apache and MySQL config files with syntax validation (prevents saving invalid configs that could crash the server).
*   **Module Manager:** GUI for enabling and disabling Apache modules safely.
*   **Log Management:** View error logs and clear them with a single click.
*   **Privilege Management:** Automatically handles root privileges using `pkexec` for service management.

## Requirements

This application is built for Linux systems running a standard LAMP stack.

*   **Operating System:** Linux (Tested on Debian and Ubuntu, but should work on most distributions).
*   **Dependencies:**
    *   `libgtk-3-0`
    *   `libnotify-bin` (for desktop notifications)
    *   `pkexec` / `policykit-1`
    *   Apache2 and MySQL (or MariaDB)

## Building from Source

The full source code is included. This project is written in **FreeBASIC**.

To build the project, ensure you have the FreeBASIC compiler (`fbc`) and GTK3 development libraries installed (`libgtk-3-dev`), then run:

```bash
./build.sh
```

This will compile the application and generate a Debian package (`.deb`) in the `deb_dist` folder.

## Feedback & Support

If you have any questions, run into problems, or find that it doesn't work on your specific Linux distribution, please let me know. I am happy to make adjustments to get it working for you.

**Email:** allpraise@gmail.c0m

### A Note on Other Platforms
While this is currently a Linux-only tool, I am open to porting it. If anyone specifically wants a version for **OS/2**, **BSD**, or **OS/X**, please email me. Also if you want a feature, ask me - I may do it.
#### BUGS
I'm pretty sure I've worked the wrinkles out. If need please let me know. I promise I'll fix it.

---
*Source code is included. Happy coding!*
