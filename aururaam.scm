#!/usr/bin/env -S guile --no-auto-compile -s
!#
;;; Aururaam - GUI helpers for CLI tools included in SteamOS
;;; Requires: guile 3.0, kdialog, konsole, python3, wget, nmcli, bsdtar.

(use-modules (ice-9 and-let-star)
             (ice-9 getopt-long)
             (ice-9 i18n)
             (ice-9 match)
             (ice-9 popen)
             (ice-9 textual-ports)
             (srfi srfi-1))

(define app-name "Aururaam")


;;; Translations: one entry per message. English first, then the other
;;; languages in alphabetical order. Strings are `simple-format' templates.

(define translations
  '((menu-title
     (eng . "Aururaam – Choose an action")
     (jpn . "Aururaam – 操作を選択")
     (spa . "Aururaam – Elegir una acción"))
    (menu-prompt
     (eng . "What would you like to do?")
     (jpn . "何をしますか？")
     (spa . "¿Qué quieres hacer?"))
    (share-action
     (eng . "🌐 Share directory via HTTP")
     (jpn . "🌐 HTTPでディレクトリを共有")
     (spa . "🌐 Compartir directorio por HTTP"))
    (download-action
     (eng . "⬇️ Download file (wget)")
     (jpn . "⬇️ ファイルをダウンロード（wget）")
     (spa . "⬇️ Descargar archivo (wget)"))
    (extract-action
     (eng . "📦 Extract archive")
     (jpn . "📦 アーカイブを展開")
     (spa . "📦 Extraer archivo comprimido"))
    (choose-share
     (eng . "Choose directory to share")
     (jpn . "共有するディレクトリを選択")
     (spa . "Elige el directorio que quieres compartir"))
    (choose-download
     (eng . "Choose download destination")
     (jpn . "保存先ディレクトリを選択")
     (spa . "Elige el directorio de destino"))
    (bind-title
     (eng . "Choose server address")
     (jpn . "サーバーアドレスを選択")
     (spa . "Elegir dirección del servidor"))
    (bind-prompt
     (eng . "Which address and port should the server bind to?")
     (jpn . "サーバーをどのアドレスとポートで待ち受けますか？")
     (spa . "¿En qué dirección y puerto debe escuchar el servidor?"))
    (other
     (eng . "Other address / port…")
     (jpn . "その他のアドレス / ポート…")
     (spa . "Otra dirección / puerto…"))
    (ip-prompt
     (eng . "IP address or hostname to bind to:")
     (jpn . "バインドするIPアドレスまたはホスト名：")
     (spa . "Dirección IP o nombre de host:"))
    (port-prompt
     (eng . "Port number:")
     (jpn . "ポート番号：")
     (spa . "Número de puerto:"))
    (url-prompt
     (eng . "Full download URL:")
     (jpn . "ダウンロードURL：")
     (spa . "URL completa de descarga:"))
    (invalid-port
     (eng . "Invalid port. Enter a number between 1 and 65535.")
     (jpn . "ポート番号が正しくありません。1～65535の数字を入力してください。")
     (spa . "Puerto no válido. Introduce un número entre 1 y 65535."))
    (invalid-dir
     (eng . "The directory does not exist or is not accessible.")
     (jpn . "ディレクトリが存在しないか、アクセスできません。")
     (spa . "El directorio no existe o no se puede acceder a él."))
    (missing-tool
     (eng . "Required program not found:")
     (jpn . "必要なプログラムが見つかりません：")
     (spa . "No se encuentra el programa necesario:"))
    (server-info
     (eng . "Starting HTTP server. Close the Konsole window to stop it.")
     (jpn . "HTTPサーバーを起動します。停止するにはKonsoleウィンドウを閉じてください。")
     (spa . "Iniciando el servidor HTTP. Cierra la ventana de Konsole para detenerlo."))
    (download-info
     (eng . "Starting wget in a Konsole window.")
     (jpn . "Konsoleウィンドウでwgetを起動します。")
     (spa . "Iniciando wget en una ventana de Konsole."))
    (extract-prompt
     (eng . "Choose an archive to extract")
     (jpn . "展開するアーカイブを選択")
     (spa . "Elige el archivo comprimido que quieres extraer"))
    (choose-extract
     (eng . "Choose extraction destination")
     (jpn . "展開先ディレクトリを選択")
     (spa . "Elige el directorio donde extraer"))
    (extract-info
     (eng . "Starting extraction in a Konsole window.")
     (jpn . "Konsoleウィンドウで展開を開始します。")
     (spa . "Iniciando la extracción en una ventana de Konsole."))
    (all-interfaces
     (eng . "all interfaces")
     (jpn . "すべてのインターフェース")
     (spa . "todas las interfaces"))
    (directory
     (eng . "Directory: ~a")
     (jpn . "ディレクトリ：~a")
     (spa . "Directorio: ~a"))
    (bind
     (eng . "Bind: ~a")
     (jpn . "待ち受けアドレス：~a")
     (spa . "Dirección de escucha: ~a"))
    (privileged-port
     (eng . "Ports 1 to 1023 are privileged and normally only root can use them, so the server will probably fail to start. Continue anyway, or cancel to choose another port.")
     (jpn . "1～1023番は特権ポートで、通常はrootしか使用できないため、サーバーの起動に失敗する可能性があります。このまま続けるか、キャンセルして別のポートを選んでください。")
     (spa . "Los puertos del 1 al 1023 son privilegiados y normalmente solo root puede usarlos, así que es probable que el servidor no arranque. Continúa de todos modos o cancela para elegir otro puerto."))))

(define (t lang key . args)
  "Translate KEY into LANG, falling back to English, then to the key name."
  (let* ((entry (or (assq-ref translations key) '()))
         (template (or (assq-ref entry lang)
                       (assq-ref entry 'eng)
                       (symbol->string key))))
    (apply simple-format #f template args)))


;;; Pure functions

(define usage
  "Usage: aururaam.scm [--language eng|jpn|spa] [--directory DIR]

  --language, -l   UI language (eng, jpn, or spa; otherwise use the system locale)
  --directory, -d  Use this directory, don't ask
  --help, -h       Show this help
")

(define option-spec
  '((language (single-char #\l) (value #t))
    (directory (single-char #\d) (value #t))
    (help (single-char #\h) (value #f))))

(define (normalize-language name)
  (let ((name (string-downcase name)))
    (cond ((or (string-prefix? "es" name) (string-prefix? "spa" name)) 'spa)
          ((or (string-prefix? "ja" name) (string-prefix? "jpn" name)) 'jpn)
          (else 'eng))))

(define (first-non-empty strings)
  (find (lambda (s) (and s (not (string-null? s)))) strings))

(define digits (string->char-set "0123456789"))

(define (parse-port text)
  "Return TEXT as a port number, or #f if it is not one."
  (and (not (string-null? text))
       (string-every digits text)
       (let ((port (string->number text 10)))
         (and (<= 1 port 65535) port))))

(define (parse-ipv4 output)
  "Extract the first address from nmcli output such as \"10.0.0.2/24\"."
  (let ((address (car (string-split output #\/))))
    (and (not (string-null? address)) address)))

(define (bind-options lang wlan0-ip wlanap-ip)
  "Menu entries, each (TAG . LABEL)."
  (filter-map
   identity
   `((default . ,(simple-format #f "0.0.0.0:8000 (~a)" (t lang 'all-interfaces)))
     ,(and wlan0-ip
           `(wlan0 . ,(string-append wlan0-ip ":8000 (wlan0)")))
     ,(and wlanap-ip
           `(wlanap . ,(string-append wlanap-ip ":8000 (wlanap/dongle)")))
     (other . ,(t lang 'other)))))

(define (menu-args items)
  "Flatten ((TAG . LABEL) ...) into kdialog's alternating arguments."
  (append-map (match-lambda ((tag . label) (list (symbol->string tag) label)))
              items))


;;; Processes and the file system

(define (capture program . args)
  "Run PROGRAM without a shell. Return its output, or #f if it failed."
  (let* ((port (apply open-pipe* OPEN_READ program args))
         (output (get-string-all port))
         (status (close-pipe port)))
    (and (eqv? 0 (status:exit-val status))
         (string-trim-right output #\newline))))

(define (run-in-konsole . command)
  "Start COMMAND in a Konsole window without waiting for it."
  (let ((argv (cons* "konsole" "--hold" "-e" command)))
    (spawn "konsole" argv)))

(define (command-exists? name)
  (any (lambda (dir) (access? (string-append dir "/" name) X_OK))
       (string-split (or (getenv "PATH") "") #\:)))

(define (directory? path)
  (and=> (stat path #f)
         (lambda (info) (eq? 'directory (stat:type info)))))

(define (readable-file? path)
  (and=> (stat path #f)
         (lambda (info)
           (and (eq? 'regular (stat:type info))
                (access? path R_OK)))))

(define (interface-ipv4 device)
  ;; A void error port sends nmcli's complaints to /dev/null.
  (and=> (with-error-to-port (%make-void-port "w")
           (lambda ()
             (capture "nmcli" "-g" "ip4.address" "device" "show" device)))
         parse-ipv4))


;;; kdialog widgets. Each returns #f if the user cancels.

(define (kdialog title . args)
  (apply capture "kdialog" "--title" title args))

(define (message-box text)
  (kdialog app-name "--msgbox" text))

(define (warning-continue? text)
  (and (kdialog app-name "--warningcontinuecancel" text) #t))

(define (menu title prompt items)
  "Show ITEMS, a list of (TAG . LABEL). Return the chosen tag."
  (and=> (apply kdialog title "--menu" prompt (menu-args items))
         string->symbol))

(define* (input-box prompt #:optional (initial ""))
  (kdialog app-name "--inputbox" prompt initial))

(define (choose-directory title)
  (kdialog title "--getexistingdirectory" "."))

(define (choose-file title)
  (kdialog title "--getopenfilename" "."))


;;; Prompts built from the widgets

(define (ask-until valid? ask)
  "Call ASK until its answer satisfies VALID?. Return #f on cancel."
  (let loop ()
    (and-let* ((answer (ask)))
      (if (valid? answer) answer (loop)))))

(define (ask-port lang)
  (let loop ()
    (and-let* ((text (input-box (t lang 'port-prompt) "8000")))
      (let ((port (parse-port text)))
        (cond ((not port)
               (message-box (t lang 'invalid-port))
               (loop))
              ((or (>= port 1024)
                   (warning-continue? (t lang 'privileged-port)))
               port)
              (else (loop)))))))

(define (ask-binding lang)
  "Return (IP . PORT), or #f if the user cancels."
  (let ((wlan0-ip (interface-ipv4 "wlan0"))
        (wlanap-ip (interface-ipv4 "wlanap")))
    (match (menu (t lang 'bind-title)
                 (t lang 'bind-prompt)
                 (bind-options lang wlan0-ip wlanap-ip))
      ('default (cons "0.0.0.0" 8000))
      ('wlan0 (cons wlan0-ip 8000))
      ('wlanap (cons wlanap-ip 8000))
      ('other
       (and-let* ((ip (input-box (t lang 'ip-prompt) "0.0.0.0"))
                  ((not (string-null? ip)))
                  (port (ask-port lang)))
         (cons ip port)))
      (#f #f))))

(define (ask-destination lang preset title-key)
  "Return a writable, canonical directory: PRESET if given, else ask."
  (and-let* ((dir (if (and preset (directory? preset))
                      preset
                      (ask-until directory?
                                 (lambda ()
                                   (choose-directory (t lang title-key)))))))
    (if (access? dir (logior W_OK X_OK))
        (canonicalize-path dir)
        (begin (message-box (t lang 'invalid-dir))
               #f))))


;;; Actions

(define (share-http lang preset)
  (and-let* ((dir (or preset (choose-directory (t lang 'choose-share)))))
    (if (not (and (directory? dir) (access? dir (logior R_OK X_OK))))
        (message-box (t lang 'invalid-dir))
        (and-let* ((dir (canonicalize-path dir))
                   (binding (ask-binding lang)))
          (match binding
            ((ip . port)
             (when (warning-continue?
                    (string-join
                     (list (t lang 'server-info)
                           (t lang 'directory dir)
                           (t lang 'bind (simple-format #f "~a:~a" ip port)))
                     "\n"))
               (run-in-konsole "python3" "-m" "http.server"
                               (number->string port)
                               "--bind" ip
                               "--directory" dir))))))))

(define (download lang preset)
  (and-let* ((url (ask-until (negate string-null?)
                             (lambda () (input-box (t lang 'url-prompt)))))
             (dir (ask-destination lang preset 'choose-download)))
    (message-box (string-join (list (t lang 'download-info) url dir) "\n"))
    (run-in-konsole "wget" (string-append "--directory-prefix=" dir) "--" url)))

(define (extract-archive lang preset)
  (and-let* ((archive (ask-until readable-file?
                                 (lambda ()
                                   (choose-file (t lang 'extract-prompt)))))
             (dir (ask-destination lang preset 'choose-extract)))
    (message-box (string-join (list (t lang 'extract-info) archive dir) "\n"))
    (run-in-konsole "bsdtar" "-xvf" archive "-C" dir)))

;; Plain data: (TAG LABEL-KEY REQUIRED-PROGRAMS PROCEDURE)
(define actions
  `((share share-action ("konsole" "python3" "nmcli") ,share-http)
    (download download-action ("konsole" "wget") ,download)
    (extract extract-action ("konsole" "bsdtar") ,extract-archive)))

(define (main-menu lang preset)
  (and-let* ((choice (menu (t lang 'menu-title)
                           (t lang 'menu-prompt)
                           (map (match-lambda
                                  ((tag label . _) (cons tag (t lang label))))
                                actions))))
    (match (assq-ref actions choice)
      ((_ programs action)
       (let ((missing (find (negate command-exists?) programs)))
         (if missing
             (message-box (string-append (t lang 'missing-tool) " " missing))
             (action lang preset))))
      (#f #f))))


;;; Entry point

(define (die . lines)
  (for-each (lambda (line)
              (display line (current-error-port))
              (newline (current-error-port)))
            lines)
  (exit 2))

(define (setup-locale!)
  ;; Non-ASCII dialog text needs a UTF-8 character encoding.
  (false-if-exception (setlocale LC_ALL ""))
  (unless (string-ci=? (locale-encoding) "UTF-8")
    (false-if-exception (setlocale LC_CTYPE "C.UTF-8"))))

(define (main args)
  (setup-locale!)
  ;; getopt-long reports bad options itself and exits with status 1.
  (let* ((options (getopt-long args option-spec))
         (extra (option-ref options '() '()))
         (preset (option-ref options 'directory #f))
         (lang (normalize-language
                (or (first-non-empty
                     (cons (option-ref options 'language #f)
                           (map getenv '("LC_ALL" "LC_MESSAGES" "LANG"))))
                    "en"))))
    (cond ((option-ref options 'help #f)
           (display usage))
          ((pair? extra)
           (die (string-append "Unexpected argument: " (car extra)) usage))
          ((and preset (not (directory? preset)))
           (die (string-append "Directory not found: " preset)))
          ((not (command-exists? "kdialog"))
           (die (string-append (t lang 'missing-tool) " kdialog")))
          (else
           (main-menu lang preset)))))

(main (command-line))
