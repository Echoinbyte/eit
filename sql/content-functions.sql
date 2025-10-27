
-- Blog Management Functions
CREATE OR REPLACE FUNCTION public.create_blog(
  p_title text,
  p_description text,
  p_slug text,
  p_content text,
  p_created_by text,
  p_content_type text DEFAULT 'html',
  p_featured_image text DEFAULT NULL,
  p_tags text[] DEFAULT '{}'
)
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER
AS $function$
DECLARE
  v_blog_id text;
BEGIN
  -- Check if slug already exists
  IF EXISTS (SELECT 1 FROM blogs WHERE slug = p_slug) THEN
    RETURN json_build_object('success', false, 'error', 'Slug already exists');
  END IF;

  INSERT INTO blogs (
    title, description, slug, content, content_type, 
    created_by, featured_image, tags
  )
  VALUES (
    p_title, p_description, p_slug, p_content, p_content_type,
    p_created_by, p_featured_image, p_tags
  )
  RETURNING id INTO v_blog_id;

  RETURN json_build_object(
    'success', true, 
    'blog_id', v_blog_id,
    'message', 'Blog created successfully'
  );
EXCEPTION
  WHEN OTHERS THEN
    RETURN json_build_object('success', false, 'error', 'Failed to create blog: ' || SQLERRM);
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_blog_by_slug(p_slug text)
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER
AS $function$
DECLARE
  v_blog_data json;
BEGIN
  SELECT json_build_object(
    'id', b.id,
    'title', b.title,
    'description', b.description,
    'slug', b.slug,
    'content', b.content,
    'content_type', b.content_type,
    'is_published', b.is_published,
    'created_at', b.created_at,
    'updated_at', b.updated_at,
    'published_at', b.published_at,
    'featured_image', b.featured_image,
    'tags', b.tags,
    'author', json_build_object(
      'id', u.id,
      'username', u.username,
      'displayName', u.displayName,
      'avatar', u.avatar
    )
  ) INTO v_blog_data
  FROM blogs b
  LEFT JOIN users u ON b.created_by = u.id
  WHERE b.slug = p_slug AND b.is_published = true;

  IF v_blog_data IS NULL THEN
    RETURN json_build_object('success', false, 'error', 'Blog not found');
  END IF;

  RETURN json_build_object('success', true, 'blog', v_blog_data);
EXCEPTION
  WHEN OTHERS THEN
    RETURN json_build_object('success', false, 'error', 'Failed to get blog: ' || SQLERRM);
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_blogs(
  p_limit integer DEFAULT 10,
  p_offset integer DEFAULT 0,
  p_published_only boolean DEFAULT true
)
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER
AS $function$
DECLARE
  v_blogs json;
  v_total_count integer;
BEGIN
  -- Get total count
  SELECT COUNT(*) INTO v_total_count 
  FROM blogs b
  WHERE (NOT p_published_only OR b.is_published = true);

  -- Get blogs with author information
  SELECT COALESCE(
    (SELECT json_agg(blog_data)
     FROM (
       SELECT json_build_object(
         'id', b.id,
         'title', b.title,
         'description', b.description,
         'slug', b.slug,
         'is_published', b.is_published,
         'created_at', b.created_at,
         'updated_at', b.updated_at,
         'published_at', b.published_at,
         'featured_image', b.featured_image,
         'tags', b.tags,
         'author', json_build_object(
           'id', u.id,
           'username', u.username,
           'displayName', u.displayName,
           'avatar', u.avatar
         )
       ) as blog_data
       FROM blogs b
       LEFT JOIN users u ON b.created_by = u.id
       WHERE (NOT p_published_only OR b.is_published = true)
       ORDER BY b.created_at DESC
       LIMIT p_limit OFFSET p_offset
     ) as subquery
    ), '[]'::json
  ) INTO v_blogs;

  RETURN json_build_object(
    'success', true,
    'blogs', v_blogs,
    'total_count', v_total_count,
    'limit', p_limit,
    'offset', p_offset
  );
EXCEPTION
  WHEN OTHERS THEN
    RETURN json_build_object('success', false, 'error', 'Failed to get blogs: ' || SQLERRM);
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_user_blogs(
  p_user_id text,
  p_include_drafts boolean DEFAULT true
)
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER
AS $function$
DECLARE
  v_blogs json;
BEGIN
  SELECT COALESCE(
    (SELECT json_agg(blog_data)
     FROM (
       SELECT json_build_object(
         'id', b.id,
         'title', b.title,
         'description', b.description,
         'slug', b.slug,
         'is_published', b.is_published,
         'created_at', b.created_at,
         'updated_at', b.updated_at,
         'published_at', b.published_at,
         'featured_image', b.featured_image,
         'tags', b.tags
       ) as blog_data
       FROM blogs b
       WHERE b.created_by = p_user_id
         AND (p_include_drafts OR b.is_published = true)
       ORDER BY b.created_at DESC
     ) as subquery
    ), '[]'::json
  ) INTO v_blogs;

  RETURN json_build_object(
    'success', true,
    'blogs', v_blogs
  );
EXCEPTION
  WHEN OTHERS THEN
    RETURN json_build_object('success', false, 'error', 'Failed to get user blogs: ' || SQLERRM);
END;
$function$;

CREATE OR REPLACE FUNCTION public.update_blog(
  p_blog_id text,
  p_title text DEFAULT NULL,
  p_description text DEFAULT NULL,
  p_slug text DEFAULT NULL,
  p_content text DEFAULT NULL,
  p_content_type text DEFAULT NULL,
  p_featured_image text DEFAULT NULL,
  p_tags text[] DEFAULT NULL
)
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER
AS $function$
BEGIN
  -- Check if slug already exists (if being updated)
  IF p_slug IS NOT NULL AND EXISTS (SELECT 1 FROM blogs WHERE slug = p_slug AND id != p_blog_id) THEN
    RETURN json_build_object('success', false, 'error', 'Slug already exists');
  END IF;

  UPDATE blogs SET
    title = COALESCE(p_title, title),
    description = COALESCE(p_description, description),
    slug = COALESCE(p_slug, slug),
    content = COALESCE(p_content, content),
    content_type = COALESCE(p_content_type, content_type),
    featured_image = COALESCE(p_featured_image, featured_image),
    tags = COALESCE(p_tags, tags),
    updated_at = now()
  WHERE id = p_blog_id;

  IF NOT FOUND THEN
    RETURN json_build_object('success', false, 'error', 'Blog not found');
  END IF;

  RETURN json_build_object('success', true, 'message', 'Blog updated successfully');
EXCEPTION
  WHEN OTHERS THEN
    RETURN json_build_object('success', false, 'error', 'Failed to update blog: ' || SQLERRM);
END;
$function$;

CREATE OR REPLACE FUNCTION public.publish_blog(
  p_blog_id text,
  p_is_published boolean DEFAULT true
)
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER
AS $function$
BEGIN
  UPDATE blogs SET
    is_published = p_is_published,
    published_at = CASE 
      WHEN p_is_published AND published_at IS NULL THEN now()
      WHEN NOT p_is_published THEN NULL
      ELSE published_at
    END,
    updated_at = now()
  WHERE id = p_blog_id;

  IF NOT FOUND THEN
    RETURN json_build_object('success', false, 'error', 'Blog not found');
  END IF;

  RETURN json_build_object(
    'success', true, 
    'message', CASE WHEN p_is_published THEN 'Blog published successfully' ELSE 'Blog unpublished successfully' END
  );
EXCEPTION
  WHEN OTHERS THEN
    RETURN json_build_object('success', false, 'error', 'Failed to update blog status: ' || SQLERRM);
END;
$function$;

CREATE OR REPLACE FUNCTION public.delete_blog(p_blog_id text)
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER
AS $function$
BEGIN
  DELETE FROM blogs WHERE id = p_blog_id;

  IF NOT FOUND THEN
    RETURN json_build_object('success', false, 'error', 'Blog not found');
  END IF;

  RETURN json_build_object('success', true, 'message', 'Blog deleted successfully');
EXCEPTION
  WHEN OTHERS THEN
    RETURN json_build_object('success', false, 'error', 'Failed to delete blog: ' || SQLERRM);
END;
$function$;

-- Project Management Functions
CREATE OR REPLACE FUNCTION public.get_projects(
  p_limit integer DEFAULT 20,
  p_offset integer DEFAULT 0,
  p_approved_only boolean DEFAULT true
)
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER
AS $function$
DECLARE
  v_projects json;
  v_total_count integer;
BEGIN
  -- Get total count
  SELECT COUNT(*) INTO v_total_count 
  FROM projects p
  WHERE (NOT p_approved_only OR p.status = 'approved');

  -- Get projects with creator information
  SELECT COALESCE(
    (SELECT json_agg(project_data)
     FROM (
       SELECT json_build_object(
         'id', p.id,
         'title', p.title,
         'description', p.description,
         'deployed_url', p.deployed_url,
         'code_url', p.code_url,
         'screenshots', p.screenshots,
         'status', p.status,
         'tags', p.tags,
         'creators', p.creators,
         'creator_roles', p.creator_roles,
         'lead_creator', p.lead_creator,
         'created_at', p.created_at,
         'updated_at', p.updated_at,
         'approved_at', p.approved_at,
         'lead_creator_info', json_build_object(
           'id', u.id,
           'username', u.username,
           'displayName', u.displayName,
           'avatar', u.avatar
         )
       ) as project_data
       FROM projects p
       LEFT JOIN users u ON p.lead_creator = u.id
       WHERE (NOT p_approved_only OR p.status = 'approved')
       ORDER BY p.created_at DESC
       LIMIT p_limit OFFSET p_offset
     ) as subquery
    ), '[]'::json
  ) INTO v_projects;

  RETURN json_build_object(
    'success', true,
    'projects', v_projects,
    'total_count', v_total_count,
    'limit', p_limit,
    'offset', p_offset
  );
EXCEPTION
  WHEN OTHERS THEN
    RETURN json_build_object('success', false, 'error', 'Failed to get projects: ' || SQLERRM);
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_project_by_id(p_project_id text)
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER
AS $function$
DECLARE
  v_project_data json;
BEGIN
  SELECT json_build_object(
    'id', p.id,
    'title', p.title,
    'description', p.description,
    'deployed_url', p.deployed_url,
    'code_url', p.code_url,
    'screenshots', p.screenshots,
    'status', p.status,
    'tags', p.tags,
    'creators', p.creators,
    'creator_roles', p.creator_roles,
    'lead_creator', p.lead_creator,
    'created_at', p.created_at,
    'updated_at', p.updated_at,
    'approved_at', p.approved_at,
    'lead_creator_info', json_build_object(
      'id', u.id,
      'username', u.username,
      'displayName', u.displayName,
      'avatar', u.avatar
    )
  ) INTO v_project_data
  FROM projects p
  LEFT JOIN users u ON p.lead_creator = u.id
  WHERE p.id = p_project_id AND p.status = 'approved';

  IF v_project_data IS NULL THEN
    RETURN json_build_object('success', false, 'error', 'Project not found');
  END IF;

  RETURN json_build_object('success', true, 'project', v_project_data);
EXCEPTION
  WHEN OTHERS THEN
    RETURN json_build_object('success', false, 'error', 'Failed to get project: ' || SQLERRM);
END;
$function$;

-- User Profile Functions
CREATE OR REPLACE FUNCTION public.get_user_public_profile(p_username text)
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER
AS $function$
DECLARE
  v_user_id text;
  v_user json;
  v_result json;
BEGIN
  -- Get user info
  SELECT id INTO v_user_id FROM users WHERE LOWER(username) = LOWER(p_username);
  
  IF v_user_id IS NULL THEN
    RETURN json_build_object('success', false, 'error', 'User not found');
  END IF;

  -- Build user object
  SELECT json_build_object(
    'id', id,
    'username', username,
    'displayName', displayName,
    'bio', bio,
    'avatar', avatar,
    'role', role,
    'skills', skills,
    'createdAt', createdAt
  ) INTO v_user FROM users WHERE id = v_user_id;

  -- Return minimal profile for now
  v_result := json_build_object(
    'success', true,
    'user', v_user,
    'blogs', '[]'::json,
    'projects', '[]'::json,
    'resources', '[]'::json,
    'events', '[]'::json,
    'badges', '[]'::json
  );

  RETURN v_result;
EXCEPTION
  WHEN OTHERS THEN
    RETURN json_build_object('success', false, 'error', 'Failed to get user profile: ' || SQLERRM);
END;
$function$;

-- Event Management Functions
CREATE OR REPLACE FUNCTION public.get_events(
  p_limit integer DEFAULT 20,
  p_offset integer DEFAULT 0
)
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER
AS $function$
DECLARE
  v_active_events json;
  v_future_events json;
  v_active_count integer;
  v_future_count integer;
BEGIN
  -- Get count of active events (currently happening)
  SELECT COUNT(*) INTO v_active_count
  FROM events e
  WHERE e.is_active = true 
    AND e.start_date <= now() 
    AND (e.end_date IS NULL OR e.end_date >= now());

  -- Get count of future events
  SELECT COUNT(*) INTO v_future_count
  FROM events e
  WHERE e.is_active = true AND e.start_date > now();

  -- Get active events with creator information and registration count
  SELECT COALESCE(
    (SELECT json_agg(event_data)
     FROM (
       SELECT json_build_object(
         'id', e.id,
         'title', e.title,
         'description', e.description,
         'event_type', e.event_type,
         'event_mode', e.event_mode,
         'start_date', e.start_date,
         'end_date', e.end_date,
         'location', e.location,
         'virtual_link', e.virtual_link,
         'max_participants', e.max_participants,
         'min_role_required', e.min_role_required,
         'banner_image', e.banner_image,
         'tags', e.tags,
         'created_at', e.created_at,
         'current_registrations', COALESCE(reg_count.count, 0),
         'creator', json_build_object(
           'id', u.id,
           'username', u.username,
           'displayName', u.displayName,
           'avatar', u.avatar
         )
       ) as event_data
       FROM events e
       LEFT JOIN users u ON e.created_by = u.id
       LEFT JOIN (
         SELECT event_id, COUNT(*) as count
         FROM event_registrations
         WHERE status = 'registered'
         GROUP BY event_id
       ) reg_count ON e.id = reg_count.event_id
       WHERE e.is_active = true 
         AND e.start_date <= now() 
         AND (e.end_date IS NULL OR e.end_date >= now())
       ORDER BY e.start_date ASC
       LIMIT p_limit OFFSET p_offset
     ) as subquery
    ), '[]'::json
  ) INTO v_active_events;

  -- Get future events with creator information and registration count
  SELECT COALESCE(
    (SELECT json_agg(event_data)
     FROM (
       SELECT json_build_object(
         'id', e.id,
         'title', e.title,
         'description', e.description,
         'event_type', e.event_type,
         'event_mode', e.event_mode,
         'start_date', e.start_date,
         'end_date', e.end_date,
         'location', e.location,
         'virtual_link', e.virtual_link,
         'max_participants', e.max_participants,
         'min_role_required', e.min_role_required,
         'banner_image', e.banner_image,
         'tags', e.tags,
         'created_at', e.created_at,
         'current_registrations', COALESCE(reg_count.count, 0),
         'creator', json_build_object(
           'id', u.id,
           'username', u.username,
           'displayName', u.displayName,
           'avatar', u.avatar
         )
       ) as event_data
       FROM events e
       LEFT JOIN users u ON e.created_by = u.id
       LEFT JOIN (
         SELECT event_id, COUNT(*) as count
         FROM event_registrations
         WHERE status = 'registered'
         GROUP BY event_id
       ) reg_count ON e.id = reg_count.event_id
       WHERE e.is_active = true AND e.start_date > now()
       ORDER BY e.start_date ASC
       LIMIT p_limit OFFSET p_offset
     ) as subquery
    ), '[]'::json
  ) INTO v_future_events;

  RETURN json_build_object(
    'success', true,
    'active_events', v_active_events,
    'future_events', v_future_events,
    'active_count', v_active_count,
    'future_count', v_future_count,
    'limit', p_limit,
    'offset', p_offset
  );
EXCEPTION
  WHEN OTHERS THEN
    RETURN json_build_object('success', false, 'error', 'Failed to get events: ' || SQLERRM);
END;
$function$;

CREATE OR REPLACE FUNCTION public.register_for_event(
  p_event_id text,
  p_user_id text
)
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER
AS $function$
DECLARE
  v_event_record RECORD;
  v_user_role user_role;
  v_current_registrations integer;
  v_registration_id text;
BEGIN
  -- Get event details
  SELECT id, max_participants, min_role_required, is_active, start_date, end_date
  INTO v_event_record
  FROM events
  WHERE id = p_event_id;

  IF NOT FOUND THEN
    RETURN json_build_object('success', false, 'error', 'Event not found');
  END IF;

  -- Check if event is active
  IF NOT v_event_record.is_active THEN
    RETURN json_build_object('success', false, 'error', 'Event is not active');
  END IF;

  -- Check if event is still upcoming or currently active
  IF v_event_record.start_date <= now() AND (v_event_record.end_date IS NOT NULL AND v_event_record.end_date < now()) THEN
    RETURN json_build_object('success', false, 'error', 'Event has ended');
  END IF;

  -- Get user role
  SELECT role INTO v_user_role FROM users WHERE id = p_user_id;

  IF NOT FOUND THEN
    RETURN json_build_object('success', false, 'error', 'User not found');
  END IF;

  -- Check if user meets minimum role requirement
  IF v_user_role::text < v_event_record.min_role_required::text THEN
    RETURN json_build_object('success', false, 'error', 'Be a member to join this event');
  END IF;

  -- Check if user is already registered
  IF EXISTS (SELECT 1 FROM event_registrations WHERE event_id = p_event_id AND user_id = p_user_id) THEN
    RETURN json_build_object('success', false, 'error', 'Already registered for this event');
  END IF;

  -- Get current registration count
  SELECT COUNT(*) INTO v_current_registrations
  FROM event_registrations
  WHERE event_id = p_event_id AND status = 'registered';

  -- Check if event is full
  IF v_event_record.max_participants IS NOT NULL AND v_current_registrations >= v_event_record.max_participants THEN
    RETURN json_build_object('success', false, 'error', 'Maximum participants reached');
  END IF;

  -- Register the user
  INSERT INTO event_registrations (event_id, user_id, status)
  VALUES (p_event_id, p_user_id, 'registered')
  RETURNING id INTO v_registration_id;

  RETURN json_build_object(
    'success', true,
    'message', 'Successfully registered for event',
    'registration_id', v_registration_id
  );
EXCEPTION
  WHEN OTHERS THEN
    RETURN json_build_object('success', false, 'error', 'Failed to register for event: ' || SQLERRM);
END;
$function$;

