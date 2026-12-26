# Visible Line DXF Exporter
# SketchUp 8 / Ruby 1.8.6 compatible
#
# Exports the model edges currently visible from the active camera
# as a 2D DXF file (LINE entities, millimeters at 96 dpi).

require 'sketchup.rb'

module VisibleLineDXF

  PIXEL_TO_MM = 25.4 / 96.0
  SAMPLE_PIXELS = 3.0

  # Distance tolerance in SketchUp internal inches.
  DEPTH_TOLERANCE = 0.12

  # Pull test point slightly toward camera eye to reduce false self-occlusion.
  EYE_PULL_RATIO = 0.006

  # Require center ray to pass occlusion check (prevents bleeding through holes/corners).
  STRICT_CENTER_RAY = true

  # Optional: cull edges whose adjacent faces all face away from camera.
  # Keep false for through-holes if inner walls should remain visible.
  CULL_ALL_BACKFACE_EDGES = false

  # Deduplicate identical 2D segments (rounded to 0.01 mm).
  DEDUPLICATE_2D = true

  def self.layer_visible?(entity)
    return false if entity.hidden?
    return false if entity.layer && !entity.layer.visible?
    true
  rescue
    false
  end

  def self.edge_backfacing?(edge, transformation, eye)
    faces = edge.faces
    return false if faces.nil? || faces.empty?

    center = edge.bounds.center.transform(transformation)
    view_dir = eye - center
    return false if view_dir.length < 1e-6
    view_dir.normalize!

    faces.all? do |f|
      n = f.normal.transform(transformation)
      n.normalize!
      (n % view_dir) <= 0.02
    end
  rescue
    false
  end

  def self.collect_edges(entities, transformation, eye, result)
    entities.each do |entity|
      next unless layer_visible?(entity)

      if entity.is_a?(Sketchup::Edge)
        if CULL_ALL_BACKFACE_EDGES && edge_backfacing?(entity, transformation, eye)
          next
        end
        p1 = entity.start.position.transform(transformation)
        p2 = entity.end.position.transform(transformation)
        result << [p1, p2]

      elsif entity.is_a?(Sketchup::Group) ||
            entity.is_a?(Sketchup::ComponentInstance)
        tr = transformation * entity.transformation
        collect_edges(entity.definition.entities, tr, eye, result)
      end
    end
  end

  def self.occluded_at?(model, ray, world_point)
    hit = model.raytest(ray, true)
    return false unless hit

    hit_point = hit[0]
    ray_origin = ray[0]

    hit_dist = ray_origin.distance(hit_point)
    edge_dist = ray_origin.distance(world_point)

    return false if (hit_dist - edge_dist).abs <= DEPTH_TOLERANCE
    hit_dist < (edge_dist - DEPTH_TOLERANCE)
  rescue
    false
  end

  def self.visible_point?(model, view, eye, world_point, sx, sy)
    vec_to_eye = eye - world_point
    test_point = world_point
    if vec_to_eye.length > 1e-6
      test_point = world_point.offset(vec_to_eye, vec_to_eye.length * EYE_PULL_RATIO)
    end

    ray_center = view.pickray(sx, sy)
    center_occluded = occluded_at?(model, ray_center, test_point)

    if STRICT_CENTER_RAY
      return false if center_occluded
      neighbors = [
        [0.5,  0.0],
        [-0.5, 0.0],
        [0.0,  0.5],
        [0.0, -0.5]
      ]
      neighbors.any? do |ox, oy|
        !occluded_at?(model, view.pickray(sx + ox, sy + oy), test_point)
      end
    else
      return true unless center_occluded
      offsets = [
        [1.0,  0.0],
        [-1.0, 0.0],
        [0.0,  1.0],
        [0.0, -1.0]
      ]
      visible_hits = 0
      offsets.each do |ox, oy|
        visible_hits += 1 unless occluded_at?(model, view.pickray(sx + ox, sy + oy), test_point)
      end
      visible_hits >= 4
    end
  rescue
    false
  end

  def self.to_dxf(x, y, height)
    [
      x * PIXEL_TO_MM,
      (height - y) * PIXEL_TO_MM
    ]
  end

  def self.segment_key(p1, p2)
    a = [(p1[0] * 100.0).round, (p1[1] * 100.0).round]
    b = [(p2[0] * 100.0).round, (p2[1] * 100.0).round]
    if a[0] < b[0] || (a[0] == b[0] && a[1] <= b[1])
      [a, b]
    else
      [b, a]
    end
  end

  def self.write_line(file, p1, p2)
    return if (p1[0] - p2[0]).abs < 1e-4 && (p1[1] - p2[1]).abs < 1e-4

    file.puts "0"
    file.puts "LINE"
    file.puts "8"
    file.puts "VISIBLE_EDGES"
    file.puts "10"
    file.puts p1[0]
    file.puts "20"
    file.puts p1[1]
    file.puts "30"
    file.puts "0"
    file.puts "11"
    file.puts p2[0]
    file.puts "21"
    file.puts p2[1]
    file.puts "31"
    file.puts "0"
  end

  def self.export
    model = Sketchup.active_model
    view = model.active_view
    eye = view.camera.eye

    edges = []
    collect_edges(model.entities, Geom::Transformation.new, eye, edges)

    height = view.vpheight
    width = view.vpwidth

    filename = UI.savepanel(
      "Save DXF File",
      "",
      "visible_lines.dxf"
    )
    return unless filename

    if filename[-4, 4].to_s.downcase != ".dxf"
      filename += ".dxf"
    end

    visible_count = 0
    seen = {}

    File.open(filename, "w") do |file|
      file.puts "0\nSECTION\n2\nHEADER\n9\n$INSUNITS\n70\n4\n0\nENDSEC"
      file.puts "0\nSECTION\n2\nENTITIES"

      edges.each do |edge|
        a = view.screen_coords(edge[0])
        b = view.screen_coords(edge[1])
        next unless a && b

        dx = b.x - a.x
        dy = b.y - a.y
        projected_length = Math.sqrt(dx * dx + dy * dy)
        next if projected_length < 1.0

        steps = (projected_length / SAMPLE_PIXELS).ceil
        steps = 1 if steps < 1

        previous = nil

        0.upto(steps) do |i|
          t = i.to_f / steps
          world = Geom::Point3d.new(
            edge[0].x + (edge[1].x - edge[0].x) * t,
            edge[0].y + (edge[1].y - edge[0].y) * t,
            edge[0].z + (edge[1].z - edge[0].z) * t
          )

          screen = view.screen_coords(world)
          sx = screen.x
          sy = screen.y

          inside = sx >= 0 && sx <= width && sy >= 0 && sy <= height
          visible = inside && visible_point?(model, view, eye, world, sx, sy)

          if visible
            current = to_dxf(sx, sy, height)

            if previous
              if DEDUPLICATE_2D
                key = segment_key(previous, current)
                unless seen[key]
                  seen[key] = true
                  write_line(file, previous, current)
                  visible_count += 1
                end
              else
                write_line(file, previous, current)
                visible_count += 1
              end
            end

            previous = current
          else
            previous = nil
          end
        end
      end

      file.puts "0\nENDSEC\n0\nEOF"
    end

    UI.messagebox(
      "DXF export complete.\n" +
      "Exported segments: #{visible_count}\n" +
      filename
    )
  rescue => e
    detail = e.message
    begin
      detail += "\n" + e.backtrace[0].to_s
    rescue
    end
    UI.messagebox("DXF export error:\n" + detail)
  end

  unless file_loaded?(__FILE__)
    UI.menu("Plugins").add_item("Export Visible Lines to DXF") {
      self.export
    }
    file_loaded(__FILE__)
  end

end
