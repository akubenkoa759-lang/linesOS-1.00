[org 0x7e00]
[bits 16]

start:
    ; Включаем графический режим VGA 320x200 (256 цветов)
    mov ax, 0x0013
    int 0x10

    ; Настраиваем видеосегмент 0xA000 в ES
    mov ax, 0xA000
    mov es, ax

    ; Инициализируем PS/2 мышь через BIOS
    call init_mouse

    ; Начальные координаты мыши (центр экрана)
    mov word [mouse_x], 160
    mov word [mouse_y], 100
    mov byte [calc_open], 1     ; Калькулятор сразу открыт при старте
    mov byte [calc_state], 0
    mov byte [num1], 0
    mov byte [num2], 0
    mov byte [op], 0
    mov byte [res], 0

main_loop:
    ; 1. Отрисовываем весь кадр (рабочий стол, окна, курсор)
    call draw_desktop
    cmp byte [calc_open], 1
    jne .skip_calc
    call draw_calc_window
.skip_calc:
    call draw_cursor

    ; Небольшая задержка, чтобы экран не мерцал в v86
    mov cx, 0x0001
    mov dx, 0x86A0
    mov ah, 0x86
    int 0x15

    ; 2. Опрашиваем мышь (читаем пакеты из порта 0x60)
    call poll_mouse

    ; 3. Проверяем клик левой кнопкой мыши
    test byte [mouse_btn], 1
    jz main_loop                ; Если кнопка не нажата — крутим дальше

    ; Ждём отпускания кнопки (чтобы один клик не сработал 10 раз)
.wait_release:
    call poll_mouse
    test byte [mouse_btn], 1
    jnz .wait_release

    ; Обрабатываем координаты клика
    call handle_click
    jmp main_loop

; ==========================================
; ИНИЦИАЛИЗАЦИЯ И ОПРОС PS/2 МЫШИ
; ==========================================
init_mouse:
    ; Включаем вспомогательное устройство (мышь)
    call mouse_wait_write
    mov al, 0xA8
    out 0x64, al

    ; Разрешаем отправку пакетов от мыши
    call mouse_wait_write
    mov al, 0xD4
    out 0x64, al
    call mouse_wait_write
    mov al, 0xF4
    out 0x60, al
    call mouse_wait_read
    in al, 0x60                 ; Читаем подтверждение (0xFA)
    ret

poll_mouse:
    in al, 0x64
    test al, 1                  ; Есть ли данные в буфере?
    jz .no_data
    test al, 0x20               ; Это данные именно от мыши?
    jz .no_data

    ; Байт 1: кнопки и знаки смещения
    in al, 0x60
    mov [m_flags], al

    ; Байт 2: смещение по X
    call mouse_wait_read
    in al, 0x60
    cbw                         ; Расширяем знак AL -> AX
    add [mouse_x], ax

    ; Байт 3: смещение по Y (в PS/2 ось Y инвертирована)
    call mouse_wait_read
    in al, 0x60
    cbw
    sub [mouse_y], ax

    ; Ограничиваем координаты пределами экрана 320x200
    cmp word [mouse_x], 0
    jge .check_x_max
    mov word [mouse_x], 0
.check_x_max:
    cmp word [mouse_x], 312
    jle .check_y_min
    mov word [mouse_x], 312
.check_y_min:
    cmp word [mouse_y], 0
    jge .check_y_max
    mov word [mouse_y], 0
.check_y_max:
    cmp word [mouse_y], 192
    jle .save_btn
    mov word [mouse_y], 192

.save_btn:
    mov al, [m_flags]
    and al, 0x07
    mov [mouse_btn], al
.no_data:
    ret

mouse_wait_write:
    in al, 0x64
    test al, 2
    jnz mouse_wait_write
    ret

mouse_wait_read:
    in al, 0x64
    test al, 1
    jz mouse_wait_read
    ret

; ==========================================
; ОБРАБОТКА КЛИКОВ МЫШКОЙ
; ==========================================
handle_click:
    mov ax, [mouse_x]
    mov bx, [mouse_y]

    ; Клик по иконке [CALC] на рабочем столе (X: 10..42, Y: 25..50)
    cmp ax, 10
    jl .check_window
    cmp ax, 42
    jg .check_window
    cmp bx, 25
    jl .check_window
    cmp bx, 50
    jg .check_window
    mov byte [calc_open], 1
    ret

.check_window:
    cmp byte [calc_open], 1
    jne .done

    ; Клик по крестику закрытия окна [X] (X: 215..228, Y: 32..44)
    cmp ax, 215
    jl .check_buttons
    cmp ax, 228
    jg .check_buttons
    cmp bx, 32
    jl .check_buttons
    cmp bx, 44
    jg .check_buttons
    mov byte [calc_open], 0
    ret

.check_buttons:
    ; Ряд кнопок в калькуляторе (Y: 110..130)
    cmp bx, 110
    jl .done
    cmp bx, 130
    jg .done

    ; Кнопка [5] (X: 100..120)
    cmp ax, 100
    jl .done
    cmp ax, 120
    jg .btn_plus
    mov dl, 5
    call input_digit
    ret

.btn_plus:
    ; Кнопка [+] (X: 130..150)
    cmp ax, 130
    jl .done
    cmp ax, 150
    jg .btn_3
    mov byte [op], '+'
    mov byte [calc_state], 1
    ret

.btn_3:
    ; Кнопка [3] (X: 160..180)
    cmp ax, 160
    jl .done
    cmp ax, 180
    jg .btn_eq
    mov dl, 3
    call input_digit
    ret

.btn_eq:
    ; Кнопка [=] (X: 190..210)
    cmp ax, 190
    jl .done
    cmp ax, 210
    jg .done
    cmp byte [op], '+'
    jne .done
    mov al, [num1]
    add al, [num2]
    mov [res], al
    mov byte [calc_state], 2
.done:
    ret

input_digit:
    cmp byte [calc_state], 0
    jne .second
    mov [num1], dl
    ret
.second:
    mov [num2], dl
    ret

; ==========================================
; ГРАФИЧЕСКАЯ ОТРИСОВКА (VGA 320x200)
; ==========================================
draw_desktop:
    ; Заливаем весь экран цветом рабочего стола (цвет 3 - бирюзовый)
    xor di, di
    mov cx, 64000
    mov al, 3
    rep stosb

    ; Верхняя панель задач (высота 14 пикселей, цвет 7 - светло-серый)
    xor di, di
    mov cx, 320 * 14
    mov al, 7
    rep stosb

    ; Надпись linesOS 1.00 в верхней панели
    mov dh, 0
    mov dl, 1
    mov si, str_os
    mov bl, 0                   ; Чёрный цвет текста
    call print_gfx_str

    ; Иконка программы на рабочем столе (белый квадрат 32x25)
    mov cx, 10                  ; X
    mov dx, 25                  ; Y
    mov si, 32                  ; Ширина
    mov di, 25                  ; Высота
    mov al, 15                  ; Белый
    call fill_rect

    mov dh, 4
    mov dl, 1
    mov si, str_icon
    mov bl, 1                   ; Синий текст
    call print_gfx_str
    ret

draw_calc_window:
    ; Тень окна (чёрная)
    mov cx, 93
    mov dx, 33
    mov si, 140
    mov di, 120
    mov al, 0
    call fill_rect

    ; Основной корпус окна (светло-серый, цвет 7)
    mov cx, 90
    mov dx, 30
    mov si, 140
    mov di, 120
    mov al, 7
    call fill_rect

    ; Синяя шапка окна (цвет 1)
    mov cx, 92
    mov dx, 32
    mov si, 136
    mov di, 12
    mov al, 1
    call fill_rect

    ; Красная кнопка закрытия [X] (цвет 4)
    mov cx, 215
    mov dx, 32
    mov si, 13
    mov di, 12
    mov al, 4
    call fill_rect

    ; Белый экранчик калькулятора (X: 100, Y: 55, W: 120, H: 35)
    mov cx, 100
    mov dx, 55
    mov si, 120
    mov di, 35
    mov al, 15
    call fill_rect

    ; Текст заголовка окна
    mov dh, 4
    mov dl, 12
    mov si, str_calc
    mov bl, 15                  ; Белый текст
    call print_gfx_str

    ; Выводим текущее выражение на экранчик калькулятора
    mov dh, 8
    mov dl, 14
    mov al, [num1]
    add al, '0'
    mov bl, 0
    call put_gfx_char

    cmp byte [calc_state], 1
    jl .end_disp
    mov dl, 16
    mov al, [op]
    call put_gfx_char

    mov dl, 18
    mov al, [num2]
    add al, '0'
    call put_gfx_char

    cmp byte [calc_state], 2
    jl .end_disp
    mov dl, 20
    mov al, '='
    call put_gfx_char

    mov dl, 22
    mov al, [res]
    add al, '0'
    call put_gfx_char
.end_disp:

    ; Рисуем 4 кнопки: [5] [+] [3] [=]
    mov cx, 100
    call draw_btn
    mov cx, 130
    call draw_btn
    mov cx, 160
    call draw_btn
    mov cx, 190
    call draw_btn

    mov dh, 14
    mov bl, 0
    mov dl, 13
    mov al, '5'
    call put_gfx_char
    mov dl, 17
    mov al, '+'
    call put_gfx_char
    mov dl, 21
    mov al, '3'
    call put_gfx_char
    mov dl, 24
    mov al, '='
    call put_gfx_char
    ret

draw_btn:
    mov dx, 110
    mov si, 20
    mov di, 20
    mov al, 15
    call fill_rect
    ret

draw_cursor:
    ; Рисуем классическую белую стрелку курсора 8x8 пикселей
    mov si, cursor_bitmap
    mov dx, [mouse_y]
    mov bx, 8                   ; 8 строк
.row:
    mov cx, [mouse_x]
    mov ah, 8                   ; 8 столбцов
    lodsb
    mov dl, al                  ; Маска строки
.col:
    test dl, 0x80
    jz .next_px
    push dx
    push ax
    ; Вычисляем адрес пикселя: Y * 320 + X
    mov ax, [mouse_y]
    add ax, 8
    sub ax, bx
    mov di, 320
    mul di
    add ax, cx
    mov di, ax
    mov byte [es:di], 15        ; Белый пиксель курсора
    pop ax
    pop dx
.next_px:
    shl dl, 1
    inc cx
    dec ah
    jnz .col
    dec bx
    jnz .row
    ret

; Заливка прямоугольника: CX=X, DX=Y, SI=W, DI=H, AL=Color
fill_rect:
    push bx
    mov bl, al                  ; Сохраняем цвет
.y_loop:
    push cx
    push si
    ; Адрес начала строки: Y * 320 + X
    mov ax, dx
    push dx
    mov dx, 320
    mul dx
    pop dx
    add ax, cx
    mov bp, ax
.x_loop:
    mov [es:bp], bl
    inc bp
    dec si
    jnz .x_loop
    pop si
    pop cx
    inc dx
    dec di
    jnz .y_loop
    pop bx
    ret

; Вывод строки через BIOS в графическом режиме
print_gfx_str:
    lodsb
    or al, al
    jz .done
    call put_gfx_char
    inc dl
    jmp print_gfx_str
.done:
    ret

put_gfx_char:
    push ax
    push bx
    push cx
    push dx
    mov ah, 0x02                ; Ставим курсор BIOS (DH=row, DL=col)
    xor bh, bh
    int 0x10
    pop dx
    pop cx
    pop bx
    pop ax
    mov ah, 0x0E                ; Вывод символа в режиме телетайпа (BL=цвет)
    xor bh, bh
    int 0x10
    ret

; ==========================================
; ДАННЫЕ И СПРАЙТ КУРСОРА
; ==========================================
str_os      db 'linesOS 1.00', 0
str_icon    db 'CALC', 0
str_calc    db 'Calculator   X', 0

cursor_bitmap:
    db 10000000b
    db 11000000b
    db 11100000b
    db 11110000b
    db 11111000b
    db 11100000b
    db 10010000b
    db 00001000b

mouse_x     dw 160
mouse_y     dw 100
m_flags     db 0
mouse_btn   db 0
calc_open   db 1
calc_state  db 0
num1        db 0
num2        db 0
op          db 0
res         db 0

times 4096 - ($ - $$) db 0
