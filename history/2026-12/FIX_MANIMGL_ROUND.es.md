# Janim.jl sigue la ronda fix-manimgl de Janim.py (2026-12-05)

Lo escribe el coordinador de la ronda, en la máquina Linux (Ryzen 7 9700X, GPU AMD dedicada, RADV, Mesa 26.2.8,
Julia 1.12.6). El dueño pidió que cada decisión quedara escrita con su motivo.

## 1 · De dónde viene

La rama `fix-manimgl` de Janim.py traía 49 commits escritos en otra máquina mientras se adaptaban a Janim unas skills
sacadas del código de los vídeos de 3b1b; cada uno arreglaba un problema que esas skills habían encontrado. Se revisó,
se corrigió y se fusionó en el `main` de Janim.py; la revisión, los veredictos y el motivo de cada decisión están en
`history/2026-12/FIX_MANIMGL_REVIEW.md` de Janim.py. Después el dueño pidió la misma ronda aquí, para que las gemelas
sigan siéndolo. Tres portadores, uno por zona (la escena y las animaciones compuestas; el renderer, el compositor y los
efectos; los mobjects, la geometría, los números y la documentación), comprobaron primero con una sonda si Janim.jl
tenía el fallo o le faltaba la funcionalidad, y luego la portaron con sus tests; el coordinador integró las tres series
y verificó el conjunto.

## 2 · Las decisiones, las mismas que en Janim.py

- **Un grupo se dibuja miembro a miembro**: el relleno de cada miembro y luego su contorno. Lo hacen ManimCE y el renderer
  WebGPU de ManimGL; el orden de ManimGL 1.7 (los rellenos de un lote y luego sus contornos) era un efecto secundario de
  su lienzo por lotes y oscurecía el texto de un halo agrupado. Ahora existe `set_backstroke!`
  (`set_stroke!(m; behind = true)`), que dibuja detrás del relleno.
- **`animate(number, (set_value!, n))` deforma los glifos**, como siempre hicieron ManimGL, ManimCE y Janim.jl, y ahora
  termina siendo el número n (valor, cadena, número de glifos). Contar es cosa de los contadores.
- **Los tiempos de un grupo se construyen una vez.** `play!` no acepta `lag_ratio`, así que la retemporización que
  Janim.py revirtió nunca existió aquí.
- **Una Succession trae el mobject de cada animación en su turno**, y cada turno empieza y termina, aunque dure menos
  de un frame.
- **Un degradado con `direction` hace una rampa lineal** (255·t), como el shader de ManimGL master y ManimCE; sin ella los
  colores se siguen mezclando por cuadrados a lo largo de los puntos, como en ManimGL 1.7.

## 3 · Qué se portó

| Zona | Commits | Qué pasa ahora |
|---|---|---|
| Escena y animaciones compuestas | 6 | los turnos de la Succession; animar una parte de algo que está en escena deja la escena como está; los matching transforms copian sus partes en `begin!`; con una composición montada, lo que una animación construye para sí (contornos, destellos, copias) se dibuja en la capa de su objetivo; un play saltado interpola a 1, mueve los updaters y luego termina; `render_frame_motion` toma sus n exposiciones de una sola pasada |
| Renderer, compositor y efectos | 11 | la cabeza colapsada de un guion conserva una normal finita; orden de dibujo miembro a miembro; `set_backstroke!`; un track matte es la imagen completa de la capa siguiente; `direction` en los degradados; una imagen escrita en el sitio se vuelve a subir (CRC-32C de los bytes); los efectos siguen los ejes de la escena en todas las rutas; la intensidad de VHS escala su corrimiento de color y su `chroma_bleed` por defecto es 0,30; una gaussiana conserva su sigma en unidades de escena más allá del núcleo de 63 px; un modo de mezcla desconocido falla al construir la Layer; los diales en identidad se saltan su pasada |
| Mobjects, geometría, números y documentación | 9 | `plot!` vuelve a muestrear sobre el rango de la propia gráfica; los paths rechazan un número par de puntos y filas que no son (x, y, z); un NumberPlane responde como un Axes y los campos lo aceptan; `add_coordinate_labels!`, y ComplexPlane como su subtipo con su "i" donde la dibuja ManimGL; una DotCloud se revela, se pinta y se empareja como una forma; DecimalNumber acepta los argumentos de glifo y `set_value!` reconstruye con ellos; los contadores `ChangeDecimalToValue`, `CountInFrom` y `ChangingDecimal` (nuevos aquí), lineales salvo que se les dé un `rate_func`; la documentación: la regla de los updaters tal como se midió aquí, las trampas que quedan por diseño, `set_z_index!` frente a CE y GL 1.7 |
| Coordinador | 2 | el `set_stroke!` de una DotCloud acepta `behind`, así que `set_stroke!(grupo; opacity = 0, behind = true)` llega a un grupo que contiene una nube (ahí se cruzaba el trabajo de dos portadores: un `MethodError` encontrado en la rama integrada); los trackers y las funciones de ritmo tienen su propia página de referencia, porque la ronda llevó `api_animation` a 198,4 KiB, a 1,6 KiB del límite duro de Documenter |

## 4 · Lo que no aplicaba, y por qué

- **Rectángulos de Riemann apoyados en el eje**: Janim.jl no tiene rectángulos de Riemann.
- **El `time_span` de un grupo**: las animaciones de Janim.jl no tienen `time_span` (da `MethodError`); añadirlo es una
  funcionalidad aparte (TODO.md).
- **Revertir el `lag_ratio` de `play!`**: `play!` nunca lo aceptó.
- **`camera.background_color`**: asignarlo aquí es un `FieldError`, no un no-op silencioso; el color es
  `scene.camera.background`.
- **El aviso de `width =`**: los structs de Julia rechazan la asignación.
- **`step` con un `dt` que no mueve t**: Janim.jl llama directamente al `step!` de SciML; el guard `dt > 0` sigue siendo
  el consejo.
- **Normas del casco sin BLAS**: Janim.jl ya usaba `_hull_norm`.
- **Los mapas de coordenadas sobre arrays** ya funcionaban por broadcasting; solo se añadieron métodos para la llamada
  que escribe un usuario de Manim, `c2p(ax, xs, ys)`.

## 5 · Verificación

- La suite entera (`test/runtests.jl`, en la GPU) está en verde, con tres ficheros nuevos: `test_scene_round.jl`,
  `test_render_round.jl`, `test_mobject_round.jl`. Cada testset nuevo se vio en rojo sin su cambio.
- Frames (640×360 a 10 fps, 126 escenas de ejemplo, frente a `main`): difieren 26, todas predichas (AnimationGroupLesson
  y las 25 de render y efectos), 100 idénticas, ningún error. Los recuentos coinciden con los de Janim.py escena a escena.
- Paridad con Janim.py: de los 109 ficheros de ejemplo que tienen una escena en las dos bibliotecas, 85 daban frames
  idénticos byte a byte en las dos antes de la ronda y los mismos 85 después; 14 de ellos son escenas que la ronda cambió,
  y las dos bibliotecas las llevaron a los mismos píxeles nuevos.
- La documentación compila (Documenter 1.20.0, `checkdocs = :exports`, `warnonly = false`): `api_animation` 140,3 KiB,
  `api_trackers` 66,6 KiB.

## 6 · Lo que queda abierto (TODO.md)

`get_graph_label` centra su etiqueta sobre la curva (ManimGL y ManimCE la ponen al lado del punto; Janim.py igual que
aquí); no hay `time_span`; dos diferencias pequeñas entre las gemelas (`plot!` sobre un trazado hecho a mano conserva
aquí su rango, y `set_fill!` sobre un Group llega aquí a sus nubes y en Janim.py no).
