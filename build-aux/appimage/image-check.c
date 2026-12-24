#include <gdk-pixbuf/gdk-pixbuf.h>
#include <gtk/gtk.h>
#include <stdio.h>

int
main (int argc, char **argv)
{
  GError *error = NULL;
  GFile *file;
  GdkTexture *texture;
  GdkPixbuf *pixbuf;
  int status = 0;

  if (argc != 2)
    {
      fprintf (stderr, "Usage: %s <image-file>\n", argv[0]);
      return 2;
    }

  gtk_init ();

  file = g_file_new_for_path (argv[1]);
  texture = gdk_texture_new_from_file (file, &error);
  if (texture == NULL)
    {
      fprintf (stderr, "Failed to load texture: %s\n", error->message);
      g_clear_error (&error);
      status = 1;
    }
  else
    {
      printf ("GdkTexture: %dx%d\n",
              gdk_texture_get_width (texture),
              gdk_texture_get_height (texture));
      g_object_unref (texture);
    }
  g_object_unref (file);

  pixbuf = gdk_pixbuf_new_from_file (argv[1], &error);
  if (pixbuf == NULL)
    {
      fprintf (stderr, "Failed to load pixbuf: %s\n", error->message);
      g_clear_error (&error);
      status = 1;
    }
  else
    {
      printf ("GdkPixbuf: %dx%d\n",
              gdk_pixbuf_get_width (pixbuf),
              gdk_pixbuf_get_height (pixbuf));
      g_object_unref (pixbuf);
    }

  return status;
}
