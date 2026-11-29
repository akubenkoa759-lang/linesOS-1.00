[org 0x7e00]
[bits 16]

start:
    ; Включаем текстово-графический режим 80x25, 16 цветов
    mov ax, 0x0003
    int 0x10

    ; Скрываем мигающий курсор
    mov ah, 0x01
    mov cx, 0x2607
    int 0x10

draw_desktop:
    ; Синий фон рабочего стола
    mov ax, 0xb800
    mov es, ax
    xor di, di
    mov cx, 2000
    mov ax, 0x1F20      ; Белый текст на синем фоне (пробел)
    rep stosw

    ; Верхняя панель (шапка linesOS 1.0)
    xor di, di
    mov cx, 80
    mov ax, 0x7020      ; Чёрный текст на сером фоне
    rep stosw

    mov si, title_str
    mov di, 4           ; Отступ слева
    mov ah, 0x70
    call print_str

    ; Рисуем окно Калькулятора (центр экрана)
    mov dh, 5           ; Строка
    mov dl, 20          ; Колонка
    mov bh, 12          ; Высота
    mov bl, 40          ; Ширина
    mov ah, 0x3F        ; Белый на бирюзовом
    call draw_box

    ; Заголовок окна калькулятора
    mov dh, 5
    mov dl, 33
    mov si, calc_title
    mov ah, 0x70
    call print_at

    ; Подсказка внутри калькулятора
    mov dh, 7
    mov dl, 22
    mov si, calc_help1
    mov ah, 0x3F
    call print_at

    mov dh, 8
    mov dl, 22
    mov si, calc_help2
    mov ah, 0x3F
    call print_at

main_loop:
    call update_clock   ; Обновляем часы в правом верхнем углу

    ; Проверяем, нажата ли клавиша (без остановки часов)
    mov ah, 0x01
    int 0x16
    jz main_loop        ; Если ничего не нажато — крутим цикл дальше

    ; Считываем нажатую клавишу
    mov ah, 0x00
    int 0x16

    cmp al, 'c'         ; Нажали 'c' -> запуск расчёта в калькуляторе
    je run_calc
    cmp al, 'C'
    je run_calc
    jmp main_loop

; --- ЛОГИКА КАЛЬКУЛЯТОРА (однозначные числа для примера, напр. 5+3) ---
run_calc:
    mov dh, 11
    mov dl, 22
    mov si, prompt_str
    mov ah, 0x3E        ; Жёлтый текст
    call print_at

    ; Ввод 1-й цифры
    mov ah, 0x00
    int 0x16
    mov [num1], al
    mov dh, 13
    mov dl, 22
    mov ah, 0x3F
    call put_char

    ; Ввод знака (+, -, *, /)
    mov ah, 0x00
    int 0x16
    mov [op], al
    mov dl, 24
    call put_char

    ; Ввод 2-й цифры
    mov ah, 0x00
    int 0x16
    mov [num2], al
    mov dl, 26
    call put_char

    ; Выводим '='
    mov al, '='
    mov dl, 28
    call put_char

    ; Считаем результат
    mov al, [num1]
    sub al, '0'
    mov bl, [num2]
    sub bl, '0'

    mov cl, [op]
    cmp cl, '+'
    je do_add
    cmp cl, '-'
    je do_sub
    cmp cl, '*'
    je do_mul
    cmp cl, '/'
    je do_div
    jmp main_loop

do_add:
    add al, bl
    jmp show_res
do_sub:
    sub al, bl
    jmp show_res
do_mul:
    mul bl
    jmp show_res
do_div:
    cmp bl, 0
    je main_loop
    xor ah, ah
    div bl

show_res:
    ; Вывод двузначного или однозначного числа
    xor ah, ah
    mov bl, 10
    div bl              ; AL = десятки, AH = единицы
    add al, '0'
    add ah, '0'
    mov [res1], al
    mov [res2], ah

    mov dh, 13
    mov dl, 30
    mov al, [res1]
    mov ah, 0x3E
    call put_char
    inc dl
    mov al, [res2]
    call put_char
    jmp main_loop

; --- ЧАСЫ ИЗ BIOS ---
update_clock:
    mov ah, 0x02        ; Чтение времени RTC из BIOS
    int 0x1A            ; CH = часы, CL = минуты, DH = секунды (в BCD)

    mov di, 140         ; Правый верхний угол (строка 0, колонка 70)
    mov ah, 0x70        ; Чёрный на сером

    mov al, ch          ; Часы
    call print_bcd
    mov al, ':'
    stosw
    mov al, cl          ; Минуты
    call print_bcd
    mov al, ':'
    stosw
    mov al, dh          ; Секунды
    call print_bcd
    ret

print_bcd:
    push ax
    shr al, 4
    add al, '0'
    stosw
    pop ax
    and al, 0x0F
    add al, '0'
    stosw
    ret

; --- ВСПОМОГАТЕЛЬНЫЕ ФУНКЦИИ ОТРИСОВКИ ---
draw_box:
    ; DH=row, DL=col, BH=height, BL=width, AH=color
.row_loop:
    push dx
    push bx
    mov al, 80
    mul dh
    xor dh, dh
    add ax, dx
    shl ax, 1
    mov di, ax
.col_loop:
    mov al, ' '
    stosw
    dec bl
    jnz .col_loop
    pop bx
    pop dx
    inc dh
    dec bh
    jnz .row_loop
    ret

print_at:
    push ax
    mov al, 80
    mul dh
    xor dh, dh
    add ax, dx
    shl ax, 1
    mov di, ax
    pop ax
print_str:
    lodsb
    or al, al
    jz .done
    stosw
    jmp print_str
.done:
    ret

put_char:
    push ax
    mov al, 80
    mul dh
    xor dh, dh
    add ax, dx
    shl ax, 1
    mov di, ax
    pop ax
    stosw
    ret

; --- ДАННЫЕ ---
title_str  db 'linesOS 1.0  |  [C] Calculator', 0
calc_title db ' Calculator ', 0
calc_help1 db 'Press C to calculate', 0
calc_help2 db 'Example: type 5 + 3', 0
prompt_str db 'Enter (digit op digit):', 0
num1 db 0
num2 db 0
op   db 0
res1 db 0
res2 db 0

times 4096 - ($ - $$) db 0
