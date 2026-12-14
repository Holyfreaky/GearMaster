GEARMASTER BY HOLYFREAKY
Guía de usuario y referencia de comandos
Versión: 1.0.0 | Plataforma: Ashita v4 / Final Fantasy XI
============================================================

ACERCA DE GEARMASTER
GearMaster es un gestor de equipo y conjuntos dentro del juego. Su interfaz Royal permite explorar el equipo disponible, crear y editar conjuntos y asignar reglas automáticas según trabajo, estado de combate, acciones y mejoras (buffs). El trabajo actual aparece en la cabecera.

INSTALACIÓN E INICIO
1. Extrae la carpeta GearMaster en el directorio addons de Ashita v4.
2. Carga el addon normalmente, por ejemplo: /addon load GearMaster.
3. Escribe /gm en el chat del juego para abrir la ventana.
4. Usa la barra superior para cambiar entre las seis secciones.
Nota: /addon load es un comando de Ashita, no de GearMaster.

TODOS LOS COMANDOS DE CHAT DE GEARMASTER
------------------------------------------------------------
/gm
    Abre o cierra la ventana principal. Puede solicitar confirmación si hay cambios sin guardar.
/gm overlay
    Activa o desactiva el panel de estado de texto. La elección se guarda.
/gm tp list
    Muestra las variantes de conjunto TP registradas para el trabajo actual en el estado de GearMaster.
/gm tp next
    Cambia a la siguiente variante TP registrada del trabajo actual, de forma cíclica.
/gm tp <nombre del conjunto>
    Selecciona la variante TP o conjunto indicado para el trabajo actual, incluso si contiene espacios.
    Ejemplo: /gm tp Accuracy TP
/gm tp
    Equivale a /gm tp list.
IMPORTANTE: Estas son las ramas de comandos /gm implementadas. No existen comandos independientes /gm help, /gm equip, /gm save ni /gm reload.

INTERFAZ PRINCIPAL
------------------------------------------------------------
1. SETMAKER
    Crea y edita conjuntos mediante las 16 ranuras de equipo de FFXI. Selecciona una ranura, busca en el catálogo de objetos propios y elige un reemplazo. Iconos originales de FFXI con alternativas. Guarda conjuntos para la biblioteca y las reglas automáticas. Protección ante cambios sin guardar.

2. EQUIPMENT
    Explora el equipo del inventario y los wardrobes. Rescan actualiza el escaneo. Catálogo Royal con búsqueda, selección y detalles, incluidos augments compatibles. Se muestra la ubicación de cada objeto.

3. ACTIONS (ACTION MANAGER)
    Configura reglas automáticas para el trabajo actual. Auto Equip ON/OFF activa o desactiva los cambios automáticos.
    IDLE & TP: Define conjuntos predeterminados Idle y TP/Engaged.
    WEAPONSKILLS: Asigna conjuntos a habilidades de arma específicas.
    SPELLS & ABILITIES: Crea reglas para hechizos, grupos de hechizos, habilidades de trabajo y acciones de mascotas, con controles de tipo y ámbito.
    BUFF SETS: Busca un buff por nombre o ID numérico y asigna conjunto y trabajo, o ámbito compartido. Se aplican entre acciones.
    MY SAVED RULES: Consulta y administra reglas por trabajo y compartidas.
    ADVANCED: Registra, activa y elimina variantes TP; consulta diagnósticos de aftercast, acciones, hechizos y buffs.
    El gestor muestra trabajo, estado de combate, conjuntos Idle/TP predeterminados y número de reglas del trabajo.

4. SAVED SETS
    Explora conjuntos agrupados por trabajo, incluidos Any/Shared. Abre el Royal Set Editor, modifica ranuras, reemplaza objetos mediante la búsqueda y guarda o cancela. Hay protección ante cambios sin guardar.

5. SETTINGS
    Configura el panel opcional de estado: mostrar/ocultar, colores predefinidos o RGB, tamaño de texto, posición X/Y mediante botones o arrastre, y restauración de valores predeterminados. Estilo de iconos: símbolos de ranura o iconos originales de FFXI con alternativas. Los ajustes del panel se guardan por separado de los conjuntos.

6. BACKUPS
    Se conservan hasta cinco copias anteriores de los datos tras guardados correctos. Consulta y restaura copias previa confirmación. Create backup now crea una copia manual de datos válidos. Antes de restaurar se intenta guardar una copia de emergencia. La restauración sustituye conjuntos, reglas y valores predeterminados de trabajos. Conserva también copias externas.

PANEL DE ESTADO
------------------------------------------------------------
Muestra trabajo actual, estado de combate y conjunto correspondiente a Idle/Engaged. Normalmente no intercepta clics. Activa el modo de movimiento en Settings para arrastrarlo. Alterna rápidamente con /gm overlay.

COMPATIBILIDAD CON AUGMENTS
------------------------------------------------------------
GearMaster lee los datos adicionales de cada objeto y descodifica augments reconocidos mediante definiciones integradas, incluidas las derivadas de recursos Packer. Un augment puede tener varios efectos. Algunos formatos desconocidos o exclusivos de servidores privados no pueden identificarse. No es necesario instalar Packer ni augments.xml por separado.

FLUJO DE TRABAJO HABITUAL
------------------------------------------------------------
1. Abre GearMaster con /gm.
2. Revisa Equipment y usa Rescan si cambió el inventario.
3. Crea y guarda un conjunto en Setmaker.
4. Edita los conjuntos existentes en Saved Sets.
5. En Actions > Idle & TP, asigna los conjuntos predeterminados.
6. Añade reglas para weaponskills, hechizos, habilidades y buffs cuando sea necesario.
7. Activa Auto Equip ON si quieres cambios automáticos.
8. Opcionalmente registra variantes TP en Actions > Advanced y usa /gm tp next.
9. Usa Backups antes de cambios importantes.

NOTAS Y LIMITACIONES
------------------------------------------------------------
- Los cambios automáticos dependen de reglas, trabajo, objetos disponibles y estado del juego.
- El trabajo actual se detecta automáticamente; las reglas de trabajo y las compartidas son distintas.
- No todos los augments personalizados de servidores privados pueden descodificarse sin definiciones.
- Los mensajes sobre variantes TP aparecen en el estado de GearMaster, no necesariamente en el chat.
- Prueba el addon con Ashita v4 y tu servidor concreto.

AUTOR
Holyfreaky

Esta guía describe GearMaster 1.0.0, basado en el código verificado de v0.9.38.
