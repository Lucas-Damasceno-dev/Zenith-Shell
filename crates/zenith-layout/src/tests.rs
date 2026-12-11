    use super::*;

    #[test]
    fn test_layout_animation_snaps_small_jitter() {
        // Cápsula da barra variando 2 px por tick (texto dinâmico): encaixa, sem reiniciar a mola
        use std::time::{Duration, Instant};
        let mk = |x: f32, w: f32| ComputedBox { x, y: 0.0, width: w, height: 36.0, anim: Some((9, 1, 0.0)), ..Default::default() };
        let mut state = std::collections::HashMap::new();
        let t0 = Instant::now();
        assert!(!apply_layout_animations(&mut [mk(223.0, 920.0)], &mut state, t0));
        let mut b = [mk(222.0, 922.0)];
        assert!(!apply_layout_animations(&mut b, &mut state, t0 + Duration::from_millis(1)), "≤ SNAP_PX não anima");
        assert_eq!((b[0].x, b[0].width), (222.0, 922.0));
        // Mudança real (> SNAP_PX) continua animando
        assert!(apply_layout_animations(&mut [mk(150.0, 1060.0)], &mut state, t0 + Duration::from_millis(2)));
    }

    #[test]
    fn test_text_width_template_reserves_width() {
        let mk = |text: &str, tpl: Option<&str>| UiNode::Text {
            style: NodeStyle { width_template: tpl.map(Into::into), ..Default::default() },
            text: text.into(),
            font_size: 14.0,
            font_family: None,
            font_weight: None,
            color: Color::rgb(255, 255, 255),
        };
        let width_of = |n: UiNode| {
            let mut fs = cosmic_text::FontSystem::new();
            let mut eng = LayoutEngine::new();
            let mut out = Vec::new();
            eng.compute_into(&n, 400.0, 40.0, &mut out, Some(&mut fs));
            out[0].width
        };
        let w5 = width_of(mk("5%", Some("100%")));
        let w31 = width_of(mk("31%", Some("100%")));
        assert_eq!(w5, w31, "mesmo modelo = mesma largura, qualquer valor");
        assert!(w5 > width_of(mk("5%", None)), "modelo reserva mais que o texto curto");
    }

    #[test]
    fn test_layout_animation_springs_box_and_carries_subtree() {
        use std::time::{Duration, Instant};
        let mk = |x: f32, w: f32, anim: Option<(u64, u32, f32)>| ComputedBox { x, y: 0.0, width: w, height: 20.0, anim, ..Default::default() };
        let mut state = std::collections::HashMap::new();
        let t0 = Instant::now();
        // 1º layout: só registra (nada anima ao abrir)
        let mut boxes = vec![mk(100.0, 200.0, Some((7, 2, 0.0))), mk(110.0, 50.0, None)];
        assert!(!apply_layout_animations(&mut boxes, &mut state, t0));
        assert_eq!(boxes[0].x, 100.0);
        // Alvo muda: no instante da troca a caixa ainda está no lugar antigo e o filho acompanha
        let mut boxes = vec![mk(50.0, 300.0, Some((7, 2, 0.0))), mk(60.0, 50.0, None)];
        assert!(apply_layout_animations(&mut boxes, &mut state, t0 + Duration::from_millis(1)));
        assert!((boxes[0].x - 100.0).abs() < 1.0 && (boxes[0].width - 200.0).abs() < 2.0, "{:?}", (boxes[0].x, boxes[0].width));
        assert!((boxes[1].x - (60.0 + boxes[0].x - 50.0)).abs() < 0.01, "filho desloca junto");
        // Meio do caminho e depois assentado no alvo
        let mut mid = vec![mk(50.0, 300.0, Some((7, 2, 0.0))), mk(60.0, 50.0, None)];
        apply_layout_animations(&mut mid, &mut state, t0 + Duration::from_millis(60));
        assert!(mid[0].x < 100.0 && mid[0].x > 50.0, "x={}", mid[0].x);
        let mut end = vec![mk(50.0, 300.0, Some((7, 2, 0.0))), mk(60.0, 50.0, None)];
        assert!(!apply_layout_animations(&mut end, &mut state, t0 + Duration::from_secs(1)));
        assert_eq!((end[0].x, end[0].width, end[1].x), (50.0, 300.0, 60.0));
        // Caixa que sumiu do layout sai do estado
        apply_layout_animations(&mut [mk(0.0, 1.0, None)], &mut state, t0 + Duration::from_secs(2));
        assert!(state.is_empty());
    }

    #[test]
    fn test_layout_animation_scroll_does_not_trigger_spring_and_stays_synced() {
        use std::time::{Duration, Instant};

        // 1. Caso direto: b.y reduzido pelo mesmo valor que ancestor_scroll_y aumentou → sem mola
        let mk_scrolled = |x: f32, y: f32, scroll_y: f32| ComputedBox {
            x,
            y,
            width: 24.0,
            height: 8.0,
            anim: Some((42, 1, scroll_y)),
            ..Default::default()
        };
        let mut state = std::collections::HashMap::new();
        let t0 = Instant::now();
        let mut frame0 = vec![mk_scrolled(10.0, 200.0, 0.0)];
        assert!(!apply_layout_animations(&mut frame0, &mut state, t0));
        assert_eq!(frame0[0].y, 200.0);

        // Rolagem de 120 px: b.y cai para 80 e ancestor_scroll_y vai para 120
        let mut frame1 = vec![mk_scrolled(10.0, 80.0, 120.0)];
        assert!(
            !apply_layout_animations(&mut frame1, &mut state, t0 + Duration::from_millis(16)),
            "rolagem não pode disparar mola de layout"
        );
        assert_eq!(frame1[0].y, 80.0, "b.y deve acompanhar exatamente o alvo rolado");

        // 2. Caso combinado via LayoutEngine: elemento anima em X enquanto o container rola em Y
        let mut engine = LayoutEngine::new();
        let make_tree = |scroll_offset_y: f32, dot_x_width: f32| UiNode::Box {
            style: NodeStyle {
                width: Some(length(200.0)),
                height: Some(length(100.0)),
                overflow: Overflow::Scroll,
                scroll_offset_y,
                flex_direction: FlexDirection::Column,
                ..Default::default()
            },
            children: vec![UiNode::Box {
                style: NodeStyle {
                    width: Some(length(dot_x_width)),
                    height: Some(length(20.0)),
                    margin: [50.0, 0.0, 0.0, 0.0],
                    flex_shrink: 0.0,
                    animate: Some("dot".into()),
                    ..Default::default()
                },
                children: vec![],
                on_click: None,
                on_right_click: None,
                on_middle_click: None,
                on_scroll_up: None,
                on_scroll_down: None,
                tooltip: None,
            }, UiNode::Box {
                style: NodeStyle { width: Some(length(10.0)), height: Some(length(300.0)), flex_shrink: 0.0, ..Default::default() },
                children: vec![],
                on_click: None,
                on_right_click: None,
                on_middle_click: None,
                on_scroll_up: None,
                on_scroll_down: None,
                tooltip: None,
            }],
            on_click: None,
            on_right_click: None,
            on_middle_click: None,
            on_scroll_up: None,
            on_scroll_down: None,
            tooltip: None,
        };

        let mut eng_state = std::collections::HashMap::new();
        let mut b0 = engine.compute(&make_tree(0.0, 10.0), 200.0, 100.0);
        assert!(!apply_layout_animations(&mut b0, &mut eng_state, t0));
        assert_eq!(b0[1].y, 50.0);

        // Muda largura (dispara mola em width) E rola 30 px ao mesmo tempo
        let mut b1 = engine.compute(&make_tree(30.0, 40.0), 200.0, 100.0);
        assert!(apply_layout_animations(&mut b1, &mut eng_state, t0 + Duration::from_millis(1)));
        assert!((b1[1].y - 20.0).abs() < 1e-4, "y acompanha scroll (50 - 30 = 20) sem atraso: {}", b1[1].y);

        // No meio da animação em X, rola mais 30 px: y vai direto para -10 sem atrasar a mola
        let mut b2 = engine.compute(&make_tree(60.0, 40.0), 200.0, 100.0);
        assert!(apply_layout_animations(&mut b2, &mut eng_state, t0 + Duration::from_millis(45)));
        assert!((b2[1].y - -10.0).abs() < 1e-4, "y acompanha novo scroll (50 - 60 = -10) em 100% de sincronia: {}", b2[1].y);
        assert!(b2[1].width > 10.0 && b2[1].width < 40.0, "largura ainda anima normalmente: {}", b2[1].width);

        // Verifica que scale_boxes escala ancestor_scroll_y junto com b.y
        let mut scaled = engine.compute(&make_tree(40.0, 40.0), 200.0, 100.0);
        scale_boxes(&mut scaled, 2.0);
        let (_, _, scaled_scroll) = scaled[1].anim.expect("dot anim");
        assert!((scaled_scroll - 80.0).abs() < 1e-4, "scroll_y deve escalar por s=2.0: {}", scaled_scroll);
    }

    #[test]
    fn test_layout_animation_nested_animate_no_double_displacement() {
        use std::time::{Duration, Instant};

        let mk_tree = |shift: f32| vec![
            // 0: pai com animate (subárvore 0..4)
            ComputedBox { x: 100.0 - shift, y: 10.0, width: 80.0, height: 30.0, anim: Some((1, 4, 0.0)), ..Default::default() },
            // 1: filho com animate próprio (subárvore 1..3)
            ComputedBox { x: 110.0 - shift, y: 14.0, width: 20.0, height: 10.0, anim: Some((2, 3, 0.0)), ..Default::default() },
            // 2: neto sem animate (acompanha só o filho)
            ComputedBox { x: 115.0 - shift, y: 16.0, width: 6.0, height: 6.0, anim: None, ..Default::default() },
            // 3: irmão do filho sem animate (acompanha só o pai)
            ComputedBox { x: 160.0 - shift, y: 14.0, width: 10.0, height: 10.0, anim: None, ..Default::default() },
        ];

        let mut state = std::collections::HashMap::new();
        let t0 = Instant::now();
        let mut init = mk_tree(0.0);
        assert!(!apply_layout_animations(&mut init, &mut state, t0));

        // Tudo desloca 50 px para a esquerda
        let mut moved = mk_tree(50.0);
        assert!(apply_layout_animations(&mut moved, &mut state, t0 + Duration::from_millis(1)));

        // No início da mola (~1 ms), pai e filho ainda estão perto de 100 e 110 (NÃO 110 + 50 = 160!)
        assert!((moved[0].x - 100.0).abs() < 1.0, "pai={}", moved[0].x);
        assert!((moved[1].x - 110.0).abs() < 1.0, "filho não pode somar 2x o deslocamento do pai: {}", moved[1].x);
        assert!((moved[2].x - (moved[1].x + 5.0)).abs() < 0.01, "neto acompanha somente o filho: neto={} filho={}", moved[2].x, moved[1].x);
        assert!((moved[3].x - (moved[0].x + 60.0)).abs() < 0.01, "irmão sem animate acompanha o pai: irmao={} pai={}", moved[3].x, moved[0].x);
    }

    #[test]
    fn test_layout_animation_interpolates_background_color_and_settles() {
        use std::time::{Duration, Instant};

        let mk = |bg: Color| ComputedBox {
            x: 20.0,
            y: 4.0,
            width: 32.0,
            height: 24.0,
            background_color: bg,
            anim: Some((77, 1, 0.0)),
            ..Default::default()
        };

        let from_c = Color::rgba(20, 40, 60, 0);
        let to_c = Color::rgba(220, 140, 250, 255);
        let mut state = std::collections::HashMap::new();
        let t0 = Instant::now();

        // 1º frame registra sem animar
        let mut frame0 = vec![mk(from_c)];
        assert!(!apply_layout_animations(&mut frame0, &mut state, t0));
        assert_eq!(frame0[0].background_color, from_c);

        // Troca apenas a cor (geometria idêntica): inicia mola e produz cor intermediária no meio
        let t_change = t0 + Duration::from_millis(10);
        let mut frame1 = vec![mk(to_c)];
        assert!(apply_layout_animations(&mut frame1, &mut state, t_change));
        assert_eq!(frame1[0].background_color, from_c, "no instante t=0 da mola mantém cor inicial");

        let mut mid = vec![mk(to_c)];
        assert!(apply_layout_animations(&mut mid, &mut state, t_change + Duration::from_millis(70)));
        assert!(mid[0].background_color.r > from_c.r && mid[0].background_color.r < to_c.r, "mid={:?}", mid[0].background_color);
        assert!(mid[0].background_color.g > from_c.g && mid[0].background_color.g < to_c.g, "mid={:?}", mid[0].background_color);
        assert!(mid[0].background_color.b > from_c.b && mid[0].background_color.b < to_c.b, "mid={:?}", mid[0].background_color);
        assert!(mid[0].background_color.a > from_c.a && mid[0].background_color.a < to_c.a, "mid={:?}", mid[0].background_color);

        // Ao finalizar (elapsed >= TRANSITION_SECS), assenta na cor alvo e retorna false
        let mut end = vec![mk(to_c)];
        assert!(!apply_layout_animations(&mut end, &mut state, t_change + Duration::from_secs(1)));
        assert_eq!(end[0].background_color, to_c);
    }

    #[test]
    fn test_sync_text_inputs_in_tree_updates_focus_and_selection_with_secret_mask() {
        let mut root = UiNode::Box {
            style: NodeStyle::default(),
            children: vec![
                UiNode::TextInput {
                    id: Some("plain".to_string()),
                    text: "".to_string(),
                    placeholder: String::new(),
                    font_size: 14.0,
                    color: Color::rgb(255, 255, 255),
                    placeholder_color: Color::rgb(120, 120, 120),
                    active: false,
                    cursor_pos: 0,
                    selection_range: None,
                    accent_color: None,
                    secret: false,
                    style: NodeStyle::default(),
                    on_change: None,
                    on_submit: None,
                },
                UiNode::TextInput {
                    id: Some("pass".to_string()),
                    text: "".to_string(),
                    placeholder: String::new(),
                    font_size: 14.0,
                    color: Color::rgb(255, 255, 255),
                    placeholder_color: Color::rgb(120, 120, 120),
                    active: true,
                    cursor_pos: 0,
                    selection_range: Some((0, 1)),
                    accent_color: None,
                    secret: true,
                    style: NodeStyle::default(),
                    on_change: None,
                    on_submit: None,
                },
            ],
            on_click: None,
            on_right_click: None,
            on_middle_click: None,
            on_scroll_up: None,
            on_scroll_down: None,
            tooltip: None,
        };

        sync_text_inputs_in_tree(&mut root, Some("pass"), &|id| match id {
            "pass" => ("ab".to_string(), 2, Some((0, 2))),
            _ => ("hello".to_string(), 5, None),
        });

        if let UiNode::Box { children, .. } = &root {
            if let UiNode::TextInput { active, selection_range, .. } = &children[0] {
                assert!(!active);
                assert_eq!(*selection_range, None);
            } else {
                panic!("expected TextInput");
            }
            if let UiNode::TextInput { active, text, cursor_pos, selection_range, .. } = &children[1] {
                assert!(*active);
                assert_eq!(text, "••");
                assert_eq!(*cursor_pos, 6);
                assert_eq!(*selection_range, Some((0, 6)));
            } else {
                panic!("expected TextInput");
            }
        }
    }

    #[test]
    fn test_secret_mask_maps_byte_indices_both_ways() {
        let real = "sẽnha"; // multibyte: índices de byte do real ≠ do mascarado
        assert_eq!(secret_mask(real), "•••••");
        let after_e = real.char_indices().nth(2).unwrap().0; // cursor depois de "sẽ"
        let shown = secret_to_display(real, after_e);
        assert_eq!(shown, 2 * '•'.len_utf8());
        assert_eq!(secret_to_real(real, shown), after_e);
        assert_eq!(secret_to_real(real, 99), real.len(), "além do fim prende no fim");

        let mut inp = ComputedTextInput {
            id: None, text: String::new(), placeholder: String::new(), font_size: 12.0,
            color: Color::rgb(255, 255, 255), placeholder_color: Color::rgb(255, 255, 255), active: true,
            cursor_pos: 0, selection_range: None, cursor_offset_x: 0.0, selection_rect: None,
            accent_color: None, secret: true, on_change: None, on_submit: None,
        };
        inp.sync_editor(real, real.len(), Some((0, after_e)));
        assert_eq!((inp.text.as_str(), inp.cursor_pos, inp.selection_range), ("•••••", 15, Some((0, 6))));
    }

    #[test]
    fn test_root_layout_width() {
        let mut engine = LayoutEngine::new();
        let root = UiNode::Box {
            style: NodeStyle {
                height: Some(length(44.0)),
                ..Default::default()
            },
            children: vec![
                UiNode::Box {
                    style: NodeStyle {
                        flex_grow: 1.0,
                        height: Some(length(36.0)),
                        ..Default::default()
                    },
                    children: vec![],
                    on_click: None,
                    on_right_click: None,
                    on_middle_click: None,
                    on_scroll_up: None,
                    on_scroll_down: None,
                    tooltip: None,
                }
            ],
            on_click: None,
            on_right_click: None,
            on_middle_click: None,
            on_scroll_up: None,
            on_scroll_down: None,
            tooltip: None,
        };
        let computed = engine.compute(&root, 1346.0, 44.0);
        println!("Computed boxes: {:?}", computed);
        assert_eq!(computed[0].width, 1346.0);
        assert_eq!(computed[1].width, 1346.0);
    }

    #[test]
    fn test_bar_clusters_distribution() {
        let mut engine = LayoutEngine::new();
        let root = UiNode::Box {
            style: NodeStyle {
                height: Some(length(44.0)),
                padding: [4.0, 12.0, 4.0, 12.0],
                ..Default::default()
            },
            children: vec![
                UiNode::Box {
                    style: NodeStyle {
                        flex_grow: 1.0,
                        height: Some(length(36.0)),
                        flex_direction: FlexDirection::Row,
                        ..Default::default()
                    },
                    children: vec![
                        UiNode::Box {
                            style: NodeStyle { width: Some(length(100.0)), height: Some(length(30.0)), ..Default::default() },
                            children: vec![],
                            on_click: None,
                            on_right_click: None,
                            on_middle_click: None,
                            on_scroll_up: None,
                            on_scroll_down: None,
                            tooltip: None,
                        },
                        UiNode::Box {
                            style: NodeStyle { flex_grow: 1.0, ..Default::default() },
                            children: vec![],
                            on_click: None,
                            on_right_click: None,
                            on_middle_click: None,
                            on_scroll_up: None,
                            on_scroll_down: None,
                            tooltip: None,
                        },
                        UiNode::Box {
                            style: NodeStyle { width: Some(length(80.0)), height: Some(length(30.0)), ..Default::default() },
                            children: vec![],
                            on_click: None,
                            on_right_click: None,
                            on_middle_click: None,
                            on_scroll_up: None,
                            on_scroll_down: None,
                            tooltip: None,
                        },
                        UiNode::Box {
                            style: NodeStyle { flex_grow: 1.0, ..Default::default() },
                            children: vec![],
                            on_click: None,
                            on_right_click: None,
                            on_middle_click: None,
                            on_scroll_up: None,
                            on_scroll_down: None,
                            tooltip: None,
                        },
                        UiNode::Box {
                            style: NodeStyle { width: Some(length(120.0)), height: Some(length(30.0)), ..Default::default() },
                            children: vec![],
                            on_click: None,
                            on_right_click: None,
                            on_middle_click: None,
                            on_scroll_up: None,
                            on_scroll_down: None,
                            tooltip: None,
                        },
                    ],
                    on_click: None,
                    on_right_click: None,
                    on_middle_click: None,
                    on_scroll_up: None,
                    on_scroll_down: None,
                    tooltip: None,
                }
            ],
            on_click: None,
            on_right_click: None,
            on_middle_click: None,
            on_scroll_up: None,
            on_scroll_down: None,
            tooltip: None,
        };
        let computed = engine.compute(&root, 1346.0, 44.0);
        assert_eq!(computed[0].width, 1346.0);
        // Container width = 1346 - 24 = 1322
        assert_eq!(computed[1].width, 1322.0);
        // Right cluster (last element in computed) should end near 1346 - 12 = 1334
        let right_cluster = &computed[computed.len() - 1];
        assert_eq!(right_cluster.x + right_cluster.width, 1334.0);
    }

    #[test]
    fn test_text_input_image_and_scroll_layout() {
        let mut engine = LayoutEngine::new();
        let root = UiNode::Box {
            style: NodeStyle {
                width: Some(length(400.0)),
                height: Some(length(300.0)),
                overflow: Overflow::Scroll,
                scroll_offset_y: 50.0,
                flex_direction: FlexDirection::Column,
                ..Default::default()
            },
            children: vec![
                UiNode::TextInput {
                    id: Some("search_input".to_string()),
                    text: "hello".to_string(),
                    placeholder: "Search...".to_string(),
                    font_size: 14.0,
                    color: Color::rgb(255, 255, 255),
                    placeholder_color: Color::rgb(150, 150, 150),
                    active: true,
                    cursor_pos: 5,
                    selection_range: None,
                    accent_color: None,
                    secret: false,
                    style: NodeStyle {
                        width: Some(length(300.0)),
                        // Conteúdo (336 + 32) maior que a área visível (300): rola até 68 px
                        height: Some(length(336.0)),
                        flex_shrink: 0.0,
                        ..Default::default()
                    },
                    on_change: Some("change_cb".into()),
                    on_submit: Some("submit_cb".into()),
                },
                UiNode::Image {
                    src: "/tmp/icon.png".into(),
                    style: NodeStyle {
                        width: Some(length(32.0)),
                        height: Some(length(32.0)),
                        flex_shrink: 0.0,
                        ..Default::default()
                    },
                },
            ],
            on_click: None,
            on_right_click: None,
            on_middle_click: None,
            on_scroll_up: None,
            on_scroll_down: None,
            tooltip: None,
        };

        let computed = engine.compute(&root, 400.0, 300.0);
        assert_eq!(computed.len(), 3);
        assert_eq!(computed[0].overflow, Overflow::Scroll);
        assert_eq!(computed[0].scroll_offset_y, 50.0);
        assert_eq!(computed[0].scroll_max, 68.0, "scroll_max vem do layout real");

        let input_box = &computed[1];
        assert!(input_box.text_input.is_some());
        assert_eq!(input_box.text_input.as_ref().unwrap().text, "hello");
        // Due to scroll_offset_y: 50.0, children y should be offset by -50.0
        assert_eq!(input_box.y, -50.0);

        let img_box = &computed[2];
        assert_eq!(img_box.image.as_deref(), Some("/tmp/icon.png"));
    }

    fn text(t: &str, wrap: bool) -> UiNode {
        UiNode::Text {
            text: t.into(),
            font_size: 10.0,
            color: Color::rgb(255, 255, 255),
            font_family: None,
            font_weight: None,
            style: NodeStyle { wrap, ..Default::default() },
        }
    }

    fn column(style: NodeStyle, children: Vec<UiNode>) -> UiNode {
        UiNode::Box {
            style: NodeStyle { flex_direction: FlexDirection::Column, ..style },
            children,
            on_click: None,
            on_right_click: None,
            on_middle_click: None,
            on_scroll_up: None,
            on_scroll_down: None,
            tooltip: None,
        }
    }

    #[test]
    fn test_scroll_offset_clamped_to_real_content_and_flex_grow_scroll() {
        let mut engine = LayoutEngine::new();
        // Offset além do conteúdo é limitado; container rolável com flex_grow encolhe ao espaço do pai
        let filler = |h: f32| column(NodeStyle { height: Some(length(h)), width: Some(length(10.0)), flex_shrink: 0.0, ..Default::default() }, vec![]);
        let root = column(
            NodeStyle { width: Some(length(100.0)), height: Some(length(200.0)), ..Default::default() },
            vec![
                filler(40.0),
                column(
                    NodeStyle { flex_grow: 1.0, flex_basis: Some(length(0.0)), overflow: Overflow::Scroll, scroll_offset_y: 9999.0, scroll_id: Some("pagina".into()), ..Default::default() },
                    vec![filler(300.0), filler(300.0)],
                ),
            ],
        );
        let computed = engine.compute(&root, 100.0, 200.0);
        let scroll = computed.iter().find(|b| b.overflow == Overflow::Scroll).unwrap();
        assert_eq!(scroll.height, 160.0, "flex_grow ocupa o resto (200 − 40), não a altura do conteúdo");
        assert_eq!(scroll.scroll_max, 440.0);
        assert_eq!(scroll.scroll_offset_y, 440.0, "offset limitado ao conteúdo");
        assert_eq!(scroll.scroll_id.as_deref(), Some("pagina"));
    }

    #[test]
    fn test_wrapped_text_grows_in_height_and_opacity_inherits() {
        let mut engine = LayoutEngine::new();
        let long = "palavra ".repeat(40);
        let root = column(
            NodeStyle { width: Some(length(120.0)), height: Some(length(400.0)), opacity: Some(0.5), ..Default::default() },
            vec![text(&long, true), text("curto", false)],
        );
        let computed = engine.compute(&root, 120.0, 400.0);
        let wrapped = &computed[1];
        assert!(wrapped.wrap);
        assert_eq!(wrapped.width, 120.0, "texto com quebra ocupa a largura do pai");
        assert!(wrapped.height > 10.0 * 1.3 * 5.0, "várias linhas: {}", wrapped.height);
        assert!(computed[2].y >= wrapped.y + wrapped.height, "irmão vem depois do bloco quebrado");
        assert!(computed.iter().all(|b| (b.opacity - 0.5).abs() < 1e-6), "opacidade herdada");
    }

    #[test]
    fn test_scroll_helpers_scale_focus_and_transitions() {
        let mut root = column(
            NodeStyle { overflow: Overflow::Scroll, height: Some(length(50.0)), ..Default::default() },
            vec![column(NodeStyle { overflow: Overflow::Scroll, scroll_id: Some("b".into()), ..Default::default() }, vec![])],
        );
        assert!(scroll_nth_in_tree(&mut root, 1, 30.0, 20.0), "2º container, limitado a 20");
        let saved = scroll_offsets(&root);
        assert_eq!(saved, vec![("#0".to_string(), 0.0), ("b".to_string(), 20.0)]);
        let mut fresh = root.clone();
        scroll_nth_in_tree(&mut fresh, 1, -20.0, 20.0);
        restore_scroll_offsets(&mut fresh, &saved);
        assert_eq!(scroll_offsets(&fresh), saved);

        let mut boxes = vec![
            ComputedBox { width: 10.0, height: 10.0, on_click: Some("a".into()), transition: Some((1, 7, TransitionKind::Slide)), ..Default::default() },
            ComputedBox { width: 10.0, height: 10.0, ..Default::default() },
            ComputedBox { y: 100.0, width: 10.0, height: 10.0, on_click: Some("b".into()), clip_rect: Some([0.0, 0.0, 50.0, 50.0]), ..Default::default() },
        ];
        assert_eq!(focusable_indices(&boxes), vec![0], "não clicável e fora do clip não recebem foco");
        apply_focus(&mut boxes, Some(0), Color::rgb(1, 2, 3));
        assert!(boxes[0].focused && boxes[0].border_width >= 2.0 && boxes[0].border_color == Color::rgb(1, 2, 3));
        apply_transitions(&mut boxes, |_, _| 0.5);
        assert!((boxes[0].opacity - 0.5).abs() < 1e-6 && (boxes[0].y - 5.0).abs() < 1e-6);
        scale_boxes(&mut boxes, 2.0);
        assert_eq!((boxes[0].width, boxes[0].y), (20.0, 10.0));
        assert!(spring_progress(0.0) == 0.0 && spring_progress(TRANSITION_SECS) > 0.999);
    }

    #[test]
    fn test_box_tooltip_property() {
        let mut engine = LayoutEngine::new();
        let root = UiNode::Box {
            style: NodeStyle {
                width: Some(length(200.0)),
                height: Some(length(40.0)),
                ..Default::default()
            },
            children: vec![],
            on_click: None,
            on_right_click: None,
            on_middle_click: None,
            on_scroll_up: None,
            on_scroll_down: None,
            tooltip: Some("Click to toggle Wi-Fi".into()),
        };

        let computed = engine.compute(&root, 200.0, 40.0);
        assert_eq!(computed.len(), 1);
        assert_eq!(computed[0].tooltip.as_deref(), Some("Click to toggle Wi-Fi"));
        assert!(!computed[0].tooltip_active);
    }

    #[test]
    fn test_taffy_node_recycling_on_incremental_mutations() {
        let mut engine = LayoutEngine::new();

        // 1. Initial UI Tree: Root Box with 2 children (Text + Box with child Image)
        let initial_root = UiNode::Box {
            style: NodeStyle {
                width: Some(length(500.0)),
                height: Some(length(300.0)),
                ..Default::default()
            },
            children: vec![
                UiNode::Text {
                    text: "Initial Title".into(),
                    font_size: 16.0,
                    color: Color::rgb(255, 255, 255),
                    font_family: None,
                    font_weight: None,
                    style: NodeStyle::default(),
                },
                UiNode::Box {
                    style: NodeStyle {
                        width: Some(length(200.0)),
                        height: Some(length(50.0)),
                        ..Default::default()
                    },
                    children: vec![
                        UiNode::Image {
                            src: "/path/to/icon.png".into(),
                            style: NodeStyle::default(),
                        }
                    ],
                    on_click: None,
                    on_right_click: None,
                    on_middle_click: None,
                    on_scroll_up: None,
                    on_scroll_down: None,
                    tooltip: None,
                },
            ],
            on_click: None,
            on_right_click: None,
            on_middle_click: None,
            on_scroll_up: None,
            on_scroll_down: None,
            tooltip: None,
        };

        let boxes1 = engine.compute(&initial_root, 500.0, 300.0);
        assert_eq!(boxes1.len(), 4);
        let root_id_1 = engine.root_node_id().expect("root node exists");
        let initial_count = engine.node_count();
        assert_eq!(initial_count, 4);

        // 2. Incremental Mutation: change text and width of the child box (preserving topology)
        let mutated_root = UiNode::Box {
            style: NodeStyle {
                width: Some(length(500.0)),
                height: Some(length(300.0)),
                ..Default::default()
            },
            children: vec![
                UiNode::Text {
                    text: "Updated Title".into(),
                    font_size: 16.0,
                    color: Color::rgb(200, 200, 200),
                    font_family: None,
                    font_weight: None,
                    style: NodeStyle::default(),
                },
                UiNode::Box {
                    style: NodeStyle {
                        width: Some(length(220.0)), // width mutated
                        height: Some(length(50.0)),
                        background_color: Color::rgb(10, 20, 30),
                        ..Default::default()
                    },
                    children: vec![
                        UiNode::Image {
                            src: "/path/to/icon.png".into(),
                            style: NodeStyle::default(),
                        }
                    ],
                    on_click: None,
                    on_right_click: None,
                    on_middle_click: None,
                    on_scroll_up: None,
                    on_scroll_down: None,
                    tooltip: None,
                },
            ],
            on_click: None,
            on_right_click: None,
            on_middle_click: None,
            on_scroll_up: None,
            on_scroll_down: None,
            tooltip: None,
        };

        let boxes2 = engine.compute(&mutated_root, 500.0, 300.0);
        assert_eq!(boxes2.len(), 4);
        // Root NodeId must be recycled across frame computations!
        assert_eq!(engine.root_node_id(), Some(root_id_1));
        // Node count must remain identical (zero node allocations/leakages)
        assert_eq!(engine.node_count(), initial_count);
        // Mutated width must be reflected in computed box
        assert_eq!(boxes2[2].width, 220.0);

        // 3. Child addition: add an extra box
        let expanded_root = UiNode::Box {
            style: NodeStyle {
                width: Some(length(500.0)),
                height: Some(length(300.0)),
                ..Default::default()
            },
            children: vec![
                UiNode::Text {
                    text: "Updated Title".into(),
                    font_size: 16.0,
                    color: Color::rgb(200, 200, 200),
                    font_family: None,
                    font_weight: None,
                    style: NodeStyle::default(),
                },
                UiNode::Box {
                    style: NodeStyle {
                        width: Some(length(220.0)),
                        height: Some(length(50.0)),
                        ..Default::default()
                    },
                    children: vec![
                        UiNode::Image {
                            src: "/path/to/icon.png".into(),
                            style: NodeStyle::default(),
                        }
                    ],
                    on_click: None,
                    on_right_click: None,
                    on_middle_click: None,
                    on_scroll_up: None,
                    on_scroll_down: None,
                    tooltip: None,
                },
                UiNode::Box {
                    style: NodeStyle {
                        width: Some(length(80.0)),
                        height: Some(length(40.0)),
                        ..Default::default()
                    },
                    children: vec![],
                    on_click: None,
                    on_right_click: None,
                    on_middle_click: None,
                    on_scroll_up: None,
                    on_scroll_down: None,
                    tooltip: None,
                },
            ],
            on_click: None,
            on_right_click: None,
            on_middle_click: None,
            on_scroll_up: None,
            on_scroll_down: None,
            tooltip: None,
        };

        let boxes3 = engine.compute(&expanded_root, 500.0, 300.0);
        assert_eq!(boxes3.len(), 5);
        assert_eq!(engine.root_node_id(), Some(root_id_1));
        assert_eq!(engine.node_count(), initial_count + 1);

        // 4. Child removal: remove the last child, shrinking back
        let shrunk_root = mutated_root;
        let boxes4 = engine.compute(&shrunk_root, 500.0, 300.0);
        assert_eq!(boxes4.len(), 4);
        assert_eq!(engine.root_node_id(), Some(root_id_1));
        assert_eq!(engine.node_count(), initial_count);
    }

    #[test]
    fn test_truncate_does_not_ellipsize_text_that_fits() {
        // Regressão: o Taffy arredondava a largura medida (57,6 → 57) e o texto ganhava "…" com folga
        let mut fs = cosmic_text::FontSystem::new();
        let words = ["Contínua", "Compacta", "Ilha Dinâmica", "Flutuante", "Segmentada", "Módulos Separados", "Configurações", "Notificações"];
        for size in [11.0, 12.0, 13.0, 14.0] {
            for weight in [400u16, 600, 700] {
                for w in words {
                    let t = UiNode::Text {
                        text: w.into(),
                        font_size: size,
                        color: Color::rgb(255, 255, 255),
                        font_family: None,
                        font_weight: Some(weight),
                        style: NodeStyle { truncate: true, ..Default::default() },
                    };
                    let root = column(NodeStyle { width: Some(length(400.0)), height: Some(length(40.0)), ..Default::default() }, vec![t]);
                    let mut engine = LayoutEngine::new();
                    let mut out = Vec::new();
                    engine.compute_into(&root, 400.0, 40.0, &mut out, Some(&mut fs));
                    let shown = out.iter().find_map(|b| b.text.as_ref().map(|t| t.0.to_string())).unwrap();
                    assert_eq!(shown, w, "size={} weight={}", size, weight);
                }
            }
        }
    }

    #[test]
    fn test_text_measurement_font_family_and_weight() {
        let mut buffer = cosmic_text::Buffer::new_empty(cosmic_text::Metrics::new(14.0, 18.0));
        let mut fs = cosmic_text::FontSystem::new();
        let w_normal = LayoutEngine::measure_text_substring_width(
            &mut buffer,
            Some(&mut fs),
            "Zenith Desktop Shell",
            14.0,
            Some("Inter"),
            Some(400),
        );
        let w_bold = LayoutEngine::measure_text_substring_width(
            &mut buffer,
            Some(&mut fs),
            "Zenith Desktop Shell",
            14.0,
            Some("Inter"),
            Some(700),
        );
        assert!(w_normal > 0.0);
        assert!(w_bold > 0.0);

        let w_nerd = LayoutEngine::measure_text_substring_width(
            &mut buffer,
            Some(&mut fs),
            "󰀻 WiFi Connected",
            14.0,
            None,
            None,
        );
        assert!(w_nerd > 0.0);
    }

    #[test]
    fn test_text_measurement_multiline_uses_widest_line() {
        let mut buffer = cosmic_text::Buffer::new_empty(cosmic_text::Metrics::new(14.0, 18.0));
        let mut fs = cosmic_text::FontSystem::new();
        let mut measure = |t: &str| {
            LayoutEngine::measure_text_substring_width(&mut buffer, Some(&mut fs), t, 14.0, None, None)
        };
        let w_long = measure("Zenith Desktop Shell");
        let w_multi = measure("ab\nZenith Desktop Shell");
        assert!(w_long > 0.0);
        assert!((w_multi - w_long).abs() < 0.5, "multi={} long={}", w_multi, w_long);
    }
    #[test]
    fn test_text_width_memo_keys_on_size_weight_and_family() {
        // O memo (TEXT_WIDTH_MEMO) não pode devolver a largura de outro tamanho/peso/família
        let mut buffer = cosmic_text::Buffer::new_empty(cosmic_text::Metrics::new(14.0, 18.0));
        let mut fs = cosmic_text::FontSystem::new();
        let mut m = |t: &str, size: f32, fam: Option<&str>, w: Option<u16>| {
            LayoutEngine::measure_text_substring_width(&mut buffer, Some(&mut fs), t, size, fam, w)
        };
        let a14 = m("Zenith memo", 14.0, None, None);
        assert_eq!(m("Zenith memo", 14.0, None, None), a14, "hit do memo = mesma largura");
        let a28 = m("Zenith memo", 28.0, None, None);
        assert!(a28 > a14 * 1.5, "tamanho entra na chave: {a14} vs {a28}");
        let b14 = m("Zenith memo!!", 14.0, None, None);
        assert!(b14 > a14, "texto entra na chave");
        let heavy = m("Zenith memo", 14.0, None, Some(900));
        let _ = m("Zenith memo", 14.0, Some("monospace"), None);
        assert!(heavy > 0.0);
    }

    #[test]
    fn test_scroll_offset_bounded_by_content() {
        let mut root = UiNode::Box {
            style: NodeStyle {
                width: Some(length(400.0)),
                height: Some(length(200.0)),
                overflow: Overflow::Scroll,
                scroll_offset_y: 0.0,
                ..Default::default()
            },
            children: vec![
                UiNode::Box {
                    style: NodeStyle {
                        width: Some(length(400.0)),
                        height: Some(length(300.0)),
                        ..Default::default()
                    },
                    children: vec![],
                    on_click: None,
                    on_right_click: None,
                    on_middle_click: None,
                    on_scroll_up: None,
                    on_scroll_down: None,
                    tooltip: None,
                },
            ],
            on_click: None,
            on_right_click: None,
            on_middle_click: None,
            on_scroll_up: None,
            on_scroll_down: None,
            tooltip: None,
        };

        // Scroll down past maximum content (300 - 200 = 100 max scroll)
        update_scroll_offset_in_tree(&mut root, 150.0);
        if let UiNode::Box { style, .. } = &root {
            assert_eq!(style.scroll_offset_y, 100.0, "scroll_offset_y must be clamped to max_scroll");
        }

        // Scroll up past 0
        update_scroll_offset_in_tree(&mut root, -200.0);
        if let UiNode::Box { style, .. } = &root {
            assert_eq!(style.scroll_offset_y, 0.0, "scroll_offset_y must be clamped to 0.0");
        }
    }

    #[test]
    fn test_image_fit_parse_and_gradient_kind() {
        assert_eq!(ImageFit::parse("fill"), Some(ImageFit::Fill));
        assert_eq!(ImageFit::parse("COVER"), Some(ImageFit::Cover));
        assert_eq!(ImageFit::parse(" contain "), Some(ImageFit::Contain));
        assert_eq!(ImageFit::parse("none"), None);

        assert_eq!(GradientKind::parse("linear"), Some(GradientKind::Linear));
        assert_eq!(GradientKind::parse("RADIAL"), Some(GradientKind::Radial));
        assert_eq!(GradientKind::parse("conic"), None);

        let g = GradientStyle::radial(Color::rgb(10, 20, 30), Color::rgb(40, 50, 60), 0.25, 0.75, 0.9);
        assert_eq!(g.kind, GradientKind::Radial);
        assert_eq!((g.cx, g.cy, g.radius), (0.25, 0.75, 0.9));
    }

    #[test]
    fn test_resolve_line_height_and_scale_boxes() {
        assert!((resolve_line_height(20.0, None) - 26.0).abs() < 1e-5);
        assert!((resolve_line_height(20.0, Some(1.5)) - 30.0).abs() < 1e-5);
        assert!((resolve_line_height(20.0, Some(4.0)) - 80.0).abs() < 1e-5);
        assert!((resolve_line_height(20.0, Some(28.0)) - 28.0).abs() < 1e-5);
        assert!((resolve_line_height(20.0, Some(0.0)) - 26.0).abs() < 1e-5);

        let mut boxes = vec![
            ComputedBox {
                text: Some(("mult".into(), Color::rgb(255, 255, 255), 14.0)),
                line_height: Some(1.5),
                letter_spacing: Some(0.05),
                ..Default::default()
            },
            ComputedBox {
                text: Some(("abs".into(), Color::rgb(255, 255, 255), 14.0)),
                line_height: Some(24.0),
                letter_spacing: Some(-0.02),
                ..Default::default()
            },
        ];
        scale_boxes(&mut boxes, 2.0);
        assert_eq!(boxes[0].line_height, Some(1.5), "multiplicador <= 4.0 não escala");
        assert_eq!(boxes[0].letter_spacing, Some(0.05), "letter_spacing em em não escala");
        assert_eq!(boxes[1].line_height, Some(48.0), "px absoluto > 4.0 escala por s");
        assert_eq!(boxes[1].letter_spacing, Some(-0.02));
    }

    #[test]
    fn test_letter_spacing_increases_measured_width_and_propagates() {
        let mut fs = cosmic_text::FontSystem::new();
        let mk_node = |ls: Option<f32>, lh: Option<f32>| UiNode::Box {
            style: NodeStyle {
                width: Some(length(300.0)),
                height: Some(length(80.0)),
                inner_highlight: Some(Color::rgba(255, 255, 255, 60)),
                pressed_background: Some(Color::rgb(10, 20, 30)),
                ..Default::default()
            },
            children: vec![
                UiNode::Text {
                    text: "Zenith Typography".into(),
                    font_size: 16.0,
                    color: Color::rgb(255, 255, 255),
                    font_family: None,
                    font_weight: None,
                    style: NodeStyle {
                        letter_spacing: ls,
                        line_height: lh,
                        ..Default::default()
                    },
                },
                UiNode::Image {
                    src: "icon.png".into(),
                    style: NodeStyle {
                        width: Some(length(40.0)),
                        height: Some(length(40.0)),
                        image_fit: ImageFit::Cover,
                        ..Default::default()
                    },
                },
            ],
            on_click: Some("btn".into()),
            on_right_click: None,
            on_middle_click: None,
            on_scroll_up: None,
            on_scroll_down: None,
            tooltip: None,
        };

        let mut eng = LayoutEngine::new();
        let mut out_normal = Vec::new();
        eng.compute_into(&mk_node(None, None), 300.0, 80.0, &mut out_normal, Some(&mut fs));

        let mut out_wide = Vec::new();
        eng.compute_into(&mk_node(Some(0.25), Some(1.6)), 300.0, 80.0, &mut out_wide, Some(&mut fs));

        assert!(out_wide[1].width > out_normal[1].width + 10.0, "letter_spacing=0.25em deve alargar texto: {} vs {}", out_wide[1].width, out_normal[1].width);
        assert_eq!(out_wide[0].inner_highlight, Some(Color::rgba(255, 255, 255, 60)));
        assert_eq!(out_wide[0].pressed_background, Some(Color::rgb(10, 20, 30)));
        assert_eq!(out_wide[1].letter_spacing, Some(0.25));
        assert_eq!(out_wide[1].line_height, Some(1.6));
        assert_eq!(out_wide[2].image_fit, ImageFit::Cover);
    }

    #[test]
    fn test_hover_animated_ease_out_and_reversal() {
        use std::time::{Duration, Instant};

        let mut state = HoverAnimState::new();
        let mut boxes = vec![ComputedBox {
            x: 10.0,
            y: 10.0,
            width: 100.0,
            height: 40.0,
            background_color: Color::rgb(0, 0, 0),
            hover_background: Some(Color::rgb(200, 100, 50)),
            border_color: Color::rgb(20, 20, 20),
            hover_border_color: Some(Color::rgb(120, 220, 220)),
            ..Default::default()
        }];
        let t0 = Instant::now();

        // Idle -> false, progress 0
        assert!(!apply_hover_animated(&mut boxes, None, &mut state, t0));
        assert_eq!(boxes[0].hover_progress, 0.0);

        // Pointer enters at t0 -> animating = true, hovered = true, sem flash para t=1.0 no frame 0
        assert!(apply_hover_animated(&mut boxes, Some((20.0, 20.0)), &mut state, t0));
        assert!(boxes[0].hovered);
        assert!(boxes[0].hover_progress > 0.0 && boxes[0].hover_progress <= 0.01);
        assert!(boxes[0].effective_background().r < 5, "frame 0 não pode piscar para cor cheia de hover");
        assert!(state.is_animating(t0));

        // At 50ms (50% of 100ms): ease-out cubic = 1 - 0.5^3 = 0.875
        assert!(apply_hover_animated(&mut boxes, Some((20.0, 20.0)), &mut state, t0 + Duration::from_millis(50)));
        assert!((boxes[0].hover_progress - 0.875).abs() < 1e-4, "progress={}", boxes[0].hover_progress);
        let mid_bg = boxes[0].effective_background();
        assert!(mid_bg.r > 150 && mid_bg.r < 200, "mid_bg={:?}", mid_bg);
        let mid_border = boxes[0].effective_border_color();
        assert!(mid_border.r > 90 && mid_border.r < 120, "mid_border={:?}", mid_border);

        // At 100ms: settled -> returns false, progress == 1.0
        assert!(!apply_hover_animated(&mut boxes, Some((20.0, 20.0)), &mut state, t0 + Duration::from_millis(100)));
        assert_eq!(boxes[0].hover_progress, 1.0);
        assert_eq!(boxes[0].effective_background(), Color::rgb(200, 100, 50));

        // Pointer leaves at t0 + 150ms -> fades 1 -> 0
        let t_leave = t0 + Duration::from_millis(150);
        assert!(apply_hover_animated(&mut boxes, None, &mut state, t_leave));
        assert!(!boxes[0].hovered);
        assert_eq!(boxes[0].hover_progress, 1.0);

        // 50ms after leaving: 1 - 0.875 = 0.125
        assert!(apply_hover_animated(&mut boxes, None, &mut state, t_leave + Duration::from_millis(50)));
        assert!((boxes[0].hover_progress - 0.125).abs() < 1e-4, "leave progress={}", boxes[0].hover_progress);

        // 100ms after leaving: settled at 0.0 -> returns false
        assert!(!apply_hover_animated(&mut boxes, None, &mut state, t_leave + Duration::from_millis(100)));
        assert_eq!(boxes[0].hover_progress, 0.0);
        assert_eq!(boxes[0].effective_background(), Color::rgb(0, 0, 0));
    }

    #[test]
    fn test_apply_pressed_and_effective_background() {
        let mut boxes = vec![
            // Non-clickable background container
            ComputedBox {
                x: 0.0,
                y: 0.0,
                width: 200.0,
                height: 100.0,
                background_color: Color::rgb(40, 40, 50),
                ..Default::default()
            },
            // Clickable button without explicit pressed_background
            ComputedBox {
                x: 10.0,
                y: 10.0,
                width: 80.0,
                height: 30.0,
                background_color: Color::rgb(200, 200, 200),
                on_click: Some("btn1".into()),
                ..Default::default()
            },
            // Clickable button with explicit pressed_background, clipped outside y>50
            ComputedBox {
                x: 10.0,
                y: 60.0,
                width: 80.0,
                height: 30.0,
                background_color: Color::rgb(100, 100, 100),
                pressed_background: Some(Color::rgb(12, 34, 56)),
                clip_rect: Some([0.0, 0.0, 200.0, 50.0]),
                on_click: Some("btn2".into()),
                ..Default::default()
            },
            // Transparent clickable button
            ComputedBox {
                x: 100.0,
                y: 10.0,
                width: 80.0,
                height: 30.0,
                background_color: Color::transparent(),
                on_click: Some("btn3".into()),
                ..Default::default()
            },
        ];

        // Pressing over non-clickable area hits nothing
        assert_eq!(apply_pressed(&mut boxes, Some((190.0, 90.0)), true), None);
        assert!(!boxes[0].pressed);

        // Pressing over clipped btn2 hits nothing
        assert_eq!(apply_pressed(&mut boxes, Some((20.0, 70.0)), true), None);

        // Pressing over btn1 marks index 1 and darkens light background
        assert_eq!(apply_pressed(&mut boxes, Some((20.0, 20.0)), true), Some(1));
        assert!(boxes[1].pressed);
        let pressed_c = boxes[1].effective_background();
        assert!(pressed_c.r < 200 && pressed_c.a == 255, "light bg should darken: {:?}", pressed_c);

        // Pressing over transparent btn3 yields subtle veil
        assert_eq!(apply_pressed(&mut boxes, Some((120.0, 20.0)), true), Some(3));
        assert_eq!(boxes[3].effective_background(), Color::rgba(255, 255, 255, 28));

        // Explicit pressed_background takes priority
        boxes[2].pressed = true;
        assert_eq!(boxes[2].effective_background(), Color::rgb(12, 34, 56));

        // Releasing clears pressed
        assert_eq!(apply_pressed(&mut boxes, Some((20.0, 20.0)), false), None);
        assert!(boxes.iter().all(|b| !b.pressed));
    }

    #[test]
    fn test_reduced_motion_completes_transitions_immediately_on_first_frame() {
        use std::time::{Duration, Instant};

        assert_eq!(transition_secs(false), TRANSITION_SECS);
        assert_eq!(transition_secs(true), 0.0);
        assert_eq!(effective_spring_progress(0.0, true), 1.0);
        assert_eq!(effective_spring_progress(0.0, false), 0.0);

        let from_c = Color::rgb(10, 20, 30);
        let to_c = Color::rgb(200, 180, 160);
        let mk = |x: f32, w: f32, bg: Color| ComputedBox {
            x,
            y: 12.0,
            width: w,
            height: 36.0,
            background_color: bg,
            anim: Some((55, 1, 0.0)),
            ..Default::default()
        };

        let mut state = std::collections::HashMap::new();
        let t0 = Instant::now();
        let mut frame0 = vec![mk(100.0, 200.0, from_c)];
        assert!(!apply_layout_animations_with_reduced_motion(&mut frame0, &mut state, t0, true));

        // Mudança grande de posição, largura e cor: deve assentar já no 1º frame (sem animação pendente)
        let mut frame1 = vec![mk(20.0, 340.0, to_c)];
        assert!(
            !apply_layout_animations_with_reduced_motion(&mut frame1, &mut state, t0 + Duration::from_millis(1), true),
            "reduced_motion deve completar no 1º frame sem animação pendente"
        );
        assert_eq!(frame1[0].x, 20.0);
        assert_eq!(frame1[0].width, 340.0);
        assert_eq!(frame1[0].background_color, to_c);

        // Transições de entrada (Fade/Slide) com reduced_motion mantêm opacidade e y finais (progresso 1.0)
        let mut trans_boxes = vec![ComputedBox {
            y: 24.0,
            opacity: 1.0,
            transition: Some((1, 9, TransitionKind::Slide)),
            ..Default::default()
        }];
        apply_transitions_with_reduced_motion(&mut trans_boxes, true, |_, _| 0.1);
        assert_eq!(trans_boxes[0].opacity, 1.0);
        assert_eq!(trans_boxes[0].y, 24.0);

        // Hover com reduced_motion assenta imediatamente no 1º frame sem animação pendente
        let mut hover_state = HoverAnimState::new();
        let mut hover_boxes = vec![ComputedBox {
            x: 0.0,
            y: 0.0,
            width: 100.0,
            height: 40.0,
            background_color: Color::rgb(10, 10, 10),
            hover_background: Some(Color::rgb(90, 90, 90)),
            ..Default::default()
        }];
        assert!(!apply_hover_with_reduced_motion(&mut hover_boxes, Some((20.0, 20.0)), &mut hover_state, t0, true));
        assert!(hover_boxes[0].hovered);
        assert_eq!(hover_boxes[0].hover_progress, 1.0);
        assert!(!hover_state.is_animating(t0));
    }

