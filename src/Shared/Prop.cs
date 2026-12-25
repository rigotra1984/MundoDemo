using System.Linq;
using Godot;

namespace Mundo.Shared;

/// <summary>
/// Un objeto del escenario: modelo + colision. Para agregar uno al mapa, arrastra cualquier escena
/// de escenas/props a Mundo.tscn. La colision se crea sola segun el tamaño del modelo.
/// </summary>
[Tool]
public partial class Prop : StaticBody3D
{
    public enum Shape { None, Trunk, Box, Mesh }

    [Export] public PackedScene? Model { get; set; }
    [Export] public float ModelScale { get; set; } = 1;
    [Export] public Shape Collision { get; set; } = Shape.Mesh;
    [Export] public float TrunkRadius { get; set; } = 0.4f;

    /// <summary>Radio en metros que ocupa en el suelo. Los animales lo usan para rodearlo.</summary>
    public float Footprint { get; private set; }

    public override void _Ready()
    {
        CollisionLayer = 1;
        if (Model?.Instantiate() is not Node3D model) return;
        model.Scale = Vector3.One * ModelScale;

        foreach (var mesh in model.FindChildren("*", "MeshInstance3D", true, false).OfType<MeshInstance3D>().Append(model as MeshInstance3D))
        {
            if (mesh?.Mesh == null || Collision == Shape.None) continue;
            var t = Transform3D.Identity;
            for (Node? n = mesh; n is Node3D n3; n = n.GetParent()) t = n3.Transform * t;
            var box = t * mesh.Mesh.GetAabb();
            Footprint = Mathf.Max(Footprint, Collision == Shape.Trunk ? TrunkRadius : Mathf.Max(box.Size.X, box.Size.Z) / 2);
            Shape3D shape; Vector3 center = box.GetCenter();
            if (Collision == Shape.Box) shape = new BoxShape3D { Size = box.Size };
            else if (Collision == Shape.Trunk) shape = new CylinderShape3D { Radius = TrunkRadius, Height = box.Size.Y };
            else
            {
                shape = new ConcavePolygonShape3D { Data = mesh.Mesh.GetFaces().Select(v => t * v).ToArray() };
                center = Vector3.Zero;
            }
            if (Collision == Shape.Trunk) center = new Vector3(0, center.Y, 0);
            AddChild(new CollisionShape3D { Shape = shape, Position = center });
        }
        if (DisplayServer.GetName() == "headless") model.QueueFree(); // el servidor solo necesita la colision
        else AddChild(model);
    }
}
