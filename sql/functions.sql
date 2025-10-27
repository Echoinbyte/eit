CREATE OR REPLACE FUNCTION public.create_user_account(
  p_email text, 
  p_password text, 
  p_username text
)
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER
AS $function$
DECLARE
  v_user_id text;
  v_result JSON;
BEGIN
  IF EXISTS (SELECT 1 FROM users WHERE email = p_email) THEN
    RETURN json_build_object('success', false, 'error', 'Email already registered');
  END IF;

  IF EXISTS (SELECT 1 FROM users WHERE username = p_username) THEN
    RETURN json_build_object('success', false, 'error', 'Username already taken');
  END IF;

  INSERT INTO users (email, username, password_hash, emailVerificationToken, displayName)
  VALUES (p_email, p_username, crypt(p_password, gen_salt('bf')), UPPER(encode(gen_random_bytes(3), 'hex')), p_username)
  RETURNING id INTO v_user_id;

  SELECT json_build_object(
    'success', true,
    'user', json_build_object(
      'id', u.id,
      'email', u.email,
      'username', u.username,
      'displayName', u.displayName,
      'avatar', u.avatar,
      'emailVerified', u.emailVerified,
      'role', u.role,
      'bio', u.bio,
      'skills', u.skills,
      'badges', u.badges,
      'createdAt', u.createdAt,
      'lastActiveAt', u.lastActiveAt
    ),
    'verification_code', u.emailVerificationToken
  ) INTO v_result
  FROM users u WHERE u.id = v_user_id;

  RETURN v_result;
EXCEPTION
  WHEN OTHERS THEN
    RETURN json_build_object('success', false, 'error', 'Failed to create user account: ' || SQLERRM);
END;
$function$;

CREATE OR REPLACE FUNCTION public.authenticate_user(
  p_identifier text,
  p_password text
)
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER
AS $function$
DECLARE
  v_user RECORD;
  v_result JSON;
BEGIN
  SELECT * INTO v_user FROM users WHERE email = p_identifier OR username = p_identifier;

  IF NOT FOUND THEN
    RETURN json_build_object('success', false, 'error', 'Invalid email/username or password');
  END IF;

  IF v_user.password_hash != crypt(p_password, v_user.password_hash) THEN
    RETURN json_build_object('success', false, 'error', 'Invalid email/username or password');
  END IF;

  IF NOT v_user.emailVerified THEN
    RETURN json_build_object('success', false, 'requires_verification', true, 'error', 'Please verify your email before signing in');
  END IF;

  UPDATE users SET lastActiveAt = now() WHERE id = v_user.id;

  SELECT json_build_object(
    'success', true,
    'user', json_build_object(
      'id', u.id,
      'email', u.email,
      'username', u.username,
      'displayName', u.displayName,
      'avatar', u.avatar,
      'emailVerified', u.emailVerified,
      'role', u.role,
      'bio', u.bio,
      'skills', u.skills,
      'badges', u.badges,
      'createdAt', u.createdAt,
      'lastActiveAt', u.lastActiveAt
    )
  ) INTO v_result
  FROM users u WHERE u.id = v_user.id;

  RETURN v_result;
EXCEPTION
  WHEN OTHERS THEN
    RETURN json_build_object('success', false, 'error', 'Authentication service error: ' || SQLERRM);
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_user_by_id(p_user_id text)
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER
AS $function$
DECLARE
  v_user RECORD;
  v_badge_details JSON;
BEGIN
  SELECT * INTO v_user FROM users WHERE id = p_user_id;
  
  IF NOT FOUND THEN
    RETURN json_build_object('success', false, 'error', 'User not found');
  END IF;

  SELECT json_agg(
    json_build_object(
      'id', b.id,
      'name', b.name,
      'description', b.description,
      'photo', b.photo,
      'banner', b.banner
    )
  ) INTO v_badge_details
  FROM badges b
  WHERE b.id = ANY(v_user.badges) AND b.is_active = true;

  RETURN json_build_object(
    'success', true,
    'user', json_build_object(
      'id', v_user.id,
      'email', v_user.email,
      'username', v_user.username,
      'displayName', v_user.displayName,
      'avatar', v_user.avatar,
      'emailVerified', v_user.emailVerified,
      'role', v_user.role,
      'bio', v_user.bio,
      'skills', v_user.skills,
      'badges', v_user.badges,
      'badgeDetails', COALESCE(v_badge_details, '[]'::json),
      'createdAt', v_user.createdAt,
      'updatedAt', v_user.updatedAt,
      'lastActiveAt', v_user.lastActiveAt
    )
  );
EXCEPTION
  WHEN OTHERS THEN
    RETURN json_build_object('success', false, 'error', 'Database error: ' || SQLERRM);
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_user_by_username(p_username text)
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER
AS $function$
DECLARE
  v_user RECORD;
  v_badge_details JSON;
BEGIN
  SELECT * INTO v_user FROM users WHERE username = p_username;
  
  IF NOT FOUND THEN
    RETURN json_build_object('success', false, 'error', 'User not found');
  END IF;

  SELECT json_agg(
    json_build_object(
      'id', b.id,
      'name', b.name,
      'description', b.description,
      'photo', b.photo,
      'banner', b.banner
    )
  ) INTO v_badge_details
  FROM badges b
  WHERE b.id = ANY(v_user.badges) AND b.is_active = true;

  RETURN json_build_object(
    'success', true,
    'user', json_build_object(
      'id', v_user.id,
      'email', v_user.email,
      'username', v_user.username,
      'displayName', v_user.displayName,
      'avatar', v_user.avatar,
      'emailVerified', v_user.emailVerified,
      'role', v_user.role,
      'bio', v_user.bio,
      'skills', v_user.skills,
      'badges', v_user.badges,
      'badgeDetails', COALESCE(v_badge_details, '[]'::json),
      'createdAt', v_user.createdAt,
      'updatedAt', v_user.updatedAt,
      'lastActiveAt', v_user.lastActiveAt
    )
  );
EXCEPTION
  WHEN OTHERS THEN
    RETURN json_build_object('success', false, 'error', 'Database error: ' || SQLERRM);
END;
$function$;

CREATE OR REPLACE FUNCTION public.update_user_profile(
  p_user_id text,
  p_username text DEFAULT NULL, 
  p_displayName text DEFAULT NULL, 
  p_bio text DEFAULT NULL,
  p_avatar text DEFAULT NULL,
  p_skills text[] DEFAULT NULL
)
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER
AS $function$
BEGIN
  IF p_username IS NOT NULL AND EXISTS (SELECT 1 FROM users WHERE username = p_username AND id != p_user_id) THEN
    RETURN json_build_object('success', false, 'error', 'Username already taken');
  END IF;

  UPDATE users SET
    username = COALESCE(p_username, username),
    displayName = COALESCE(p_displayName, displayName),
    bio = COALESCE(p_bio, bio),
    avatar = COALESCE(p_avatar, avatar),
    skills = COALESCE(p_skills, skills),
    updatedAt = now()
  WHERE id = p_user_id;

  IF NOT FOUND THEN
    RETURN json_build_object('success', false, 'error', 'User not found');
  END IF;

  RETURN json_build_object('success', true, 'message', 'Profile updated successfully');
EXCEPTION
  WHEN OTHERS THEN
    RETURN json_build_object('success', false, 'error', 'Update failed: ' || SQLERRM);
END;
$function$;

CREATE OR REPLACE FUNCTION public.update_user_role(
  p_user_id text,
  p_new_role user_role
)
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER
AS $function$
BEGIN
  UPDATE users SET
    role = p_new_role,
    updatedAt = now()
  WHERE id = p_user_id;

  IF NOT FOUND THEN
    RETURN json_build_object('success', false, 'error', 'User not found');
  END IF;

  RETURN json_build_object('success', true, 'message', 'User role updated successfully');
EXCEPTION
  WHEN OTHERS THEN
    RETURN json_build_object('success', false, 'error', 'Role update failed: ' || SQLERRM);
END;
$function$;

CREATE OR REPLACE FUNCTION public.verify_user_email(
  p_identifier text,
  p_verification_code text
)
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER
AS $function$
DECLARE
  v_user RECORD;
  v_clean_code text;
  v_stored_code text;
BEGIN
  v_clean_code := UPPER(TRIM(p_verification_code));
  
  SELECT * INTO v_user FROM users 
  WHERE (email = p_identifier OR username = p_identifier);
  
  IF NOT FOUND THEN
    RETURN json_build_object(
      'success', false, 
      'error', 'User not found',
      'debug', json_build_object(
        'identifier', p_identifier,
        'searched', 'email and username fields'
      )
    );
  END IF;
  
  IF v_user.emailVerified = true THEN
    RETURN json_build_object('success', false, 'error', 'Email already verified');
  END IF;
  
  v_stored_code := UPPER(TRIM(COALESCE(v_user.emailVerificationToken, '')));
  
  IF v_stored_code != v_clean_code THEN
    RETURN json_build_object(
      'success', false, 
      'error', 'Invalid verification code',
      'debug', json_build_object(
        'provided_code', v_clean_code,
        'stored_code', v_stored_code,
        'codes_match', v_stored_code = v_clean_code,
        'user_id', v_user.id,
        'email_verified', v_user.emailVerified
      )
    );
  END IF;

  UPDATE users SET 
    emailVerified = true,
    emailVerificationToken = NULL,
    updatedAt = now()
  WHERE id = v_user.id;

  RETURN json_build_object('success', true, 'message', 'Email verified successfully');
EXCEPTION
  WHEN OTHERS THEN
    RETURN json_build_object('success', false, 'error', 'Verification failed: ' || SQLERRM);
END;
$function$;

CREATE OR REPLACE FUNCTION public.resend_verification_code(
  p_identifier text
)
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER
AS $function$
DECLARE
  v_user RECORD;
  v_new_code text;
  v_last_request_time timestamp with time zone;
BEGIN
  SELECT * INTO v_user FROM users 
  WHERE (email = p_identifier OR username = p_identifier)
    AND emailVerified = false;

  IF NOT FOUND THEN
    RETURN json_build_object('success', false, 'error', 'User not found or email already verified');
  END IF;

  v_last_request_time := v_user.updatedAt;
  IF v_last_request_time IS NOT NULL AND v_last_request_time > (now() - interval '15 minutes') THEN
    RETURN json_build_object(
      'success', false, 
      'error', 'Please wait 15 minutes before requesting a new verification code',
      'debug', json_build_object(
        'last_request', v_last_request_time,
        'next_allowed', v_last_request_time + interval '15 minutes',
        'minutes_remaining', EXTRACT(EPOCH FROM (v_last_request_time + interval '15 minutes' - now())) / 60
      )
    );
  END IF;

  v_new_code := UPPER(encode(gen_random_bytes(3), 'hex'));

  UPDATE users SET 
    emailVerificationToken = v_new_code,
    updatedAt = now()
  WHERE id = v_user.id;

  RETURN json_build_object(
    'success', true, 
    'message', 'New verification code generated',
    'email', v_user.email,
    'username', v_user.username,
    'verification_code', v_new_code
  );
EXCEPTION
  WHEN OTHERS THEN
    RETURN json_build_object('success', false, 'error', 'Resend failed: ' || SQLERRM);
END;
$function$;

CREATE OR REPLACE FUNCTION public.initiate_password_reset(
  p_identifier text
)
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER
AS $function$
DECLARE
  v_user RECORD;
  v_reset_token text;
  v_last_request_time timestamp with time zone;
BEGIN
  SELECT * INTO v_user FROM users 
  WHERE (email = p_identifier OR username = p_identifier)
    AND emailVerified = true;

  IF NOT FOUND THEN
    RETURN json_build_object('success', false, 'error', 'User not found or email not verified');
  END IF;

  v_last_request_time := v_user.updatedAt;
  IF v_last_request_time IS NOT NULL AND v_last_request_time > (now() - interval '15 minutes') AND v_user.passwordResetToken IS NOT NULL THEN
    RETURN json_build_object(
      'success', false, 
      'error', 'Please wait 15 minutes before requesting another password reset',
      'debug', json_build_object(
        'last_request', v_last_request_time,
        'next_allowed', v_last_request_time + interval '15 minutes',
        'minutes_remaining', EXTRACT(EPOCH FROM (v_last_request_time + interval '15 minutes' - now())) / 60
      )
    );
  END IF;

  v_reset_token := encode(gen_random_bytes(32), 'hex');

  UPDATE users SET 
    passwordResetToken = v_reset_token,
    passwordResetExpires = now() + interval '1 hour',
    updatedAt = now()
  WHERE id = v_user.id;

  RETURN json_build_object(
    'success', true, 
    'message', 'Password reset token generated',
    'email', v_user.email,
    'username', v_user.username,
    'reset_token', v_reset_token
  );
EXCEPTION
  WHEN OTHERS THEN
    RETURN json_build_object('success', false, 'error', 'Password reset initiation failed: ' || SQLERRM);
END;
$function$;

CREATE OR REPLACE FUNCTION public.reset_password(
  p_identifier text,
  p_new_password text,
  p_reset_token text
)
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER
AS $function$
DECLARE
  v_user RECORD;
  v_clean_token text;
  v_stored_token text;
BEGIN
  v_clean_token := TRIM(p_reset_token);
  
  IF length(v_clean_token) != 64 THEN
    RETURN json_build_object(
      'success', false, 
      'error', 'Invalid or malformed reset token',
      'debug', json_build_object(
        'token_length', length(v_clean_token),
        'expected_length', 64,
        'token_preview', LEFT(v_clean_token, 8) || '...' || RIGHT(v_clean_token, 8),
        'issue', 'Token length mismatch'
      )
    );
  END IF;
  
  IF v_clean_token !~ '^[a-fA-F0-9]+$' THEN
    RETURN json_build_object(
      'success', false, 
      'error', 'Invalid or malformed reset token',
      'debug', json_build_object(
        'token_length', length(v_clean_token),
        'token_format_valid', false,
        'token_preview', LEFT(v_clean_token, 8) || '...' || RIGHT(v_clean_token, 8),
        'issue', 'Token contains non-hex characters'
      )
    );
  END IF;
  
  IF p_identifier IS NULL OR p_identifier = '' THEN
    SELECT * INTO v_user FROM users 
    WHERE passwordResetToken = v_clean_token
      AND emailVerified = true
      AND passwordResetExpires > now();
  ELSE
    SELECT * INTO v_user FROM users 
    WHERE (email = p_identifier OR username = p_identifier)
      AND emailVerified = true;
  END IF;

  IF NOT FOUND THEN
    RETURN json_build_object(
      'success', false, 
      'error', 'Invalid reset token or user not found',
      'debug', json_build_object(
        'identifier_provided', p_identifier IS NOT NULL AND p_identifier != '',
        'token_length', length(v_clean_token),
        'token_preview', LEFT(v_clean_token, 8) || '...' || RIGHT(v_clean_token, 8),
        'search_method', CASE WHEN p_identifier IS NULL OR p_identifier = '' THEN 'by_token_only' ELSE 'by_identifier' END
      )
    );
  END IF;

  v_stored_token := TRIM(COALESCE(v_user.passwordResetToken, ''));
  
  IF v_stored_token != v_clean_token OR v_stored_token = '' THEN
    RETURN json_build_object(
      'success', false, 
      'error', 'Invalid or expired reset token',
      'debug', json_build_object(
        'provided_token_length', length(v_clean_token),
        'stored_token_length', length(v_stored_token),
        'provided_preview', LEFT(v_clean_token, 8) || '...' || RIGHT(v_clean_token, 8),
        'stored_preview', CASE WHEN length(v_stored_token) > 16 THEN LEFT(v_stored_token, 8) || '...' || RIGHT(v_stored_token, 8) ELSE v_stored_token END,
        'tokens_match', v_stored_token = v_clean_token,
        'stored_token_empty', v_stored_token = '',
        'user_id', v_user.id
      )
    );
  END IF;

  IF v_user.passwordResetExpires IS NOT NULL AND v_user.passwordResetExpires < now() THEN
    RETURN json_build_object(
      'success', false, 
      'error', 'Reset token has expired',
      'debug', json_build_object(
        'token_expired_at', v_user.passwordResetExpires,
        'current_time', now()
      )
    );
  END IF;

  UPDATE users SET 
    password_hash = crypt(p_new_password, gen_salt('bf')),
    passwordResetToken = NULL,
    passwordResetExpires = NULL,
    updatedAt = now()
  WHERE id = v_user.id;

  RETURN json_build_object('success', true, 'message', 'Password reset successfully');
EXCEPTION
  WHEN OTHERS THEN
    RETURN json_build_object('success', false, 'error', 'Password reset failed: ' || SQLERRM);
END;
$function$;

CREATE OR REPLACE FUNCTION public.create_or_update_social_user(
  p_email text,
  p_name text,
  p_image text DEFAULT NULL
)
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER
AS $function$
DECLARE
  v_user RECORD;
  v_username text;
  v_counter integer := 0;
  v_base_username text;
  v_badge_details JSON;
BEGIN
  SELECT * INTO v_user FROM users WHERE email = p_email;
  
  IF FOUND THEN
    UPDATE users SET 
      avatar = COALESCE(p_image, avatar),
      lastActiveAt = now(),
      updatedAt = now()
    WHERE id = v_user.id;
    
    SELECT json_agg(
      json_build_object(
        'id', b.id,
        'name', b.name,
        'description', b.description,
        'photo', b.photo,
        'banner', b.banner
      )
    ) INTO v_badge_details
    FROM badges b
    WHERE b.id = ANY(v_user.badges) AND b.is_active = true;
    
    RETURN json_build_object(
      'success', true,
      'user', json_build_object(
        'id', v_user.id,
        'email', v_user.email,
        'username', v_user.username,
        'displayName', v_user.displayName,
        'avatar', COALESCE(p_image, v_user.avatar),
        'emailVerified', v_user.emailVerified,
        'role', v_user.role,
        'bio', v_user.bio,
        'skills', v_user.skills,
        'badges', v_user.badges,
        'badgeDetails', COALESCE(v_badge_details, '[]'::json),
        'createdAt', v_user.createdAt,
        'lastActiveAt', now()
      )
    );
  END IF;
  
  v_base_username := lower(regexp_replace(split_part(COALESCE(p_name, split_part(p_email, '@', 1)), ' ', 1), '[^a-zA-Z0-9]', '', 'g'));
  v_username := v_base_username;
  
  WHILE EXISTS (SELECT 1 FROM users WHERE username = v_username) LOOP
    v_counter := v_counter + 1;
    v_username := v_base_username || v_counter::text;
  END LOOP;
  
  INSERT INTO users (
    email, 
    username, 
    displayName, 
    avatar, 
    emailVerified,
    role,
    badges,
    skills,
    password_hash 
  )
  VALUES (
    p_email, 
    v_username, 
    COALESCE(p_name, v_username), 
    p_image, 
    true,  
    'member',  
    '{}', 
    '{}',
    'SOCIAL_LOGIN'  
  )
  RETURNING * INTO v_user;
  
  RETURN json_build_object(
    'success', true,
    'user', json_build_object(
      'id', v_user.id,
      'email', v_user.email,
      'username', v_user.username,
      'displayName', v_user.displayName,
      'avatar', v_user.avatar,
      'emailVerified', v_user.emailVerified,
      'role', v_user.role,
      'bio', v_user.bio,
      'skills', v_user.skills,
      'badges', v_user.badges,
      'badgeDetails', '[]'::json,
      'createdAt', v_user.createdAt,
      'lastActiveAt', v_user.lastActiveAt
    )
  );
  
EXCEPTION
  WHEN OTHERS THEN
    RETURN json_build_object('success', false, 'error', 'Failed to create/update social user: ' || SQLERRM);
END;
$function$;

CREATE OR REPLACE FUNCTION public.add_badge_to_user(
  p_user_id text,
  p_badge_id text
)
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER
AS $function$
DECLARE
  v_current_badges text[];
BEGIN
  SELECT badges INTO v_current_badges FROM users WHERE id = p_user_id;
  
  IF NOT FOUND THEN
    RETURN json_build_object('success', false, 'error', 'User not found');
  END IF;

  IF p_badge_id = ANY(v_current_badges) THEN
    RETURN json_build_object('success', false, 'error', 'User already has this badge');
  END IF;

  UPDATE users SET 
    badges = array_append(badges, p_badge_id),
    updatedAt = now()
  WHERE id = p_user_id;

  RETURN json_build_object('success', true, 'message', 'Badge added successfully');
EXCEPTION
  WHEN OTHERS THEN
    RETURN json_build_object('success', false, 'error', 'Failed to add badge: ' || SQLERRM);
END;
$function$;

CREATE OR REPLACE FUNCTION public.remove_badge_from_user(
  p_user_id text,
  p_badge_id text
)
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER
AS $function$
BEGIN
  UPDATE users SET 
    badges = array_remove(badges, p_badge_id),
    updatedAt = now()
  WHERE id = p_user_id;

  IF NOT FOUND THEN
    RETURN json_build_object('success', false, 'error', 'User not found');
  END IF;

  RETURN json_build_object('success', true, 'message', 'Badge removed successfully');
EXCEPTION
  WHEN OTHERS THEN
    RETURN json_build_object('success', false, 'error', 'Failed to remove badge: ' || SQLERRM);
END;
$function$;

CREATE OR REPLACE FUNCTION public.create_event(
  p_title text,
  p_description text,
  p_event_type event_type,
  p_event_mode event_mode,
  p_start_date timestamp with time zone,
  p_created_by text,
  p_end_date timestamp with time zone DEFAULT NULL,
  p_location text DEFAULT NULL,
  p_virtual_link text DEFAULT NULL,
  p_max_participants integer DEFAULT NULL,
  p_min_role_required user_role DEFAULT 'guest',
  p_banner_image text DEFAULT NULL,
  p_tags text[] DEFAULT '{}'
)
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER
AS $function$
DECLARE
  v_event_id text;
BEGIN
  INSERT INTO events (
    title, description, event_type, event_mode, start_date, end_date,
    location, virtual_link, max_participants, min_role_required,
    created_by, banner_image, tags
  )
  VALUES (
    p_title, p_description, p_event_type, p_event_mode, p_start_date, p_end_date,
    p_location, p_virtual_link, p_max_participants, p_min_role_required,
    p_created_by, p_banner_image, p_tags
  )
  RETURNING id INTO v_event_id;

  RETURN json_build_object(
    'success', true,
    'message', 'Event created successfully',
    'event_id', v_event_id
  );
EXCEPTION
  WHEN OTHERS THEN
    RETURN json_build_object('success', false, 'error', 'Failed to create event: ' || SQLERRM);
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
  v_event RECORD;
  v_user RECORD;
  v_registration_count integer;
BEGIN
  SELECT * INTO v_event FROM events WHERE id = p_event_id AND is_active = true;
  IF NOT FOUND THEN
    RETURN json_build_object('success', false, 'error', 'Event not found or inactive');
  END IF;

  SELECT * INTO v_user FROM users WHERE id = p_user_id;
  IF NOT FOUND THEN
    RETURN json_build_object('success', false, 'error', 'User not found');
  END IF;

  IF v_user.role::text < v_event.min_role_required::text THEN
    RETURN json_build_object('success', false, 'error', 'Insufficient role level for this event');
  END IF;

  IF v_event.max_participants IS NOT NULL THEN
    SELECT COUNT(*) INTO v_registration_count 
    FROM event_registrations 
    WHERE event_id = p_event_id AND status = 'registered';
    
    IF v_registration_count >= v_event.max_participants THEN
      RETURN json_build_object('success', false, 'error', 'Event is full');
    END IF;
  END IF;

  IF EXISTS (SELECT 1 FROM event_registrations WHERE event_id = p_event_id AND user_id = p_user_id) THEN
    RETURN json_build_object('success', false, 'error', 'Already registered for this event');
  END IF;

  INSERT INTO event_registrations (event_id, user_id)
  VALUES (p_event_id, p_user_id);

  RETURN json_build_object('success', true, 'message', 'Successfully registered for event');
EXCEPTION
  WHEN OTHERS THEN
    RETURN json_build_object('success', false, 'error', 'Registration failed: ' || SQLERRM);
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_user_events(
  p_user_id text,
  p_status text DEFAULT 'registered'
)
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER
AS $function$
DECLARE
  v_events JSON;
BEGIN
  SELECT json_agg(event_data ORDER BY event_data->>'start_date' DESC) INTO v_events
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
      'banner_image', e.banner_image,
      'registration_status', er.status,
      'registered_at', er.registered_at
    ) as event_data
    FROM event_registrations er
    JOIN events e ON er.event_id = e.id
    WHERE er.user_id = p_user_id 
      AND (p_status IS NULL OR er.status = p_status)
    ORDER BY e.start_date DESC
  ) as subquery;

  RETURN json_build_object(
    'success', true,
    'events', COALESCE(v_events, '[]'::json)
  );
EXCEPTION
  WHEN OTHERS THEN
    RETURN json_build_object('success', false, 'error', 'Failed to get user events: ' || SQLERRM);
END;
$function$;

CREATE OR REPLACE FUNCTION public.create_project(
  p_title text,
  p_description text,
  p_lead_creator text,
  p_deployed_url text DEFAULT NULL,
  p_code_url text DEFAULT NULL,
  p_screenshots text[] DEFAULT '{}',
  p_tags text[] DEFAULT '{}',
  p_creators text[] DEFAULT '{}',
  p_creator_roles jsonb DEFAULT '{}'
)
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER
AS $function$
DECLARE
  v_project_id text;
BEGIN
  INSERT INTO projects (
    title, description, deployed_url, code_url, screenshots, tags,
    creators, creator_roles, lead_creator
  )
  VALUES (
    p_title, p_description, p_deployed_url, p_code_url, p_screenshots, p_tags,
    p_creators, p_creator_roles, p_lead_creator
  )
  RETURNING id INTO v_project_id;

  RETURN json_build_object(
    'success', true,
    'message', 'Project created successfully',
    'project_id', v_project_id
  );
EXCEPTION
  WHEN OTHERS THEN
    RETURN json_build_object('success', false, 'error', 'Failed to create project: ' || SQLERRM);
END;
$function$;

CREATE OR REPLACE FUNCTION public.update_project_status(
  p_project_id text,
  p_status project_status,
  p_approved_by text DEFAULT NULL
)
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER
AS $function$
BEGIN
  UPDATE projects SET
    status = p_status,
    approved_by = CASE WHEN p_status = 'approved' THEN p_approved_by ELSE approved_by END,
    approved_at = CASE WHEN p_status = 'approved' THEN now() ELSE approved_at END,
    updated_at = now()
  WHERE id = p_project_id;

  IF NOT FOUND THEN
    RETURN json_build_object('success', false, 'error', 'Project not found');
  END IF;

  RETURN json_build_object('success', true, 'message', 'Project status updated successfully');
EXCEPTION
  WHEN OTHERS THEN
    RETURN json_build_object('success', false, 'error', 'Failed to update project status: ' || SQLERRM);
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_user_projects(p_user_id text)
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER
AS $function$
DECLARE
  v_projects JSON;
BEGIN
  SELECT json_agg(project_data ORDER BY project_data->>'created_at' DESC) INTO v_projects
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
      'approved_at', p.approved_at
    ) as project_data
    FROM projects p
    WHERE p.lead_creator = p_user_id OR p_user_id = ANY(p.creators)
    ORDER BY p.created_at DESC
  ) as subquery;

  RETURN json_build_object(
    'success', true,
    'projects', COALESCE(v_projects, '[]'::json)
  );
EXCEPTION
  WHEN OTHERS THEN
    RETURN json_build_object('success', false, 'error', 'Failed to get user projects: ' || SQLERRM);
END;
$function$;

CREATE OR REPLACE FUNCTION public.create_resource(
  p_title text,
  p_description text,
  p_resource_type text,
  p_url text,
  p_created_by text,
  p_thumbnail text DEFAULT NULL,
  p_tags text[] DEFAULT '{}',
  p_is_nepali_focused boolean DEFAULT false,
  p_difficulty_level text DEFAULT 'beginner'
)
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER
AS $function$
DECLARE
  v_resource_id text;
BEGIN
  INSERT INTO resources (
    title, description, resource_type, url, thumbnail, tags,
    is_nepali_focused, difficulty_level, created_by
  )
  VALUES (
    p_title, p_description, p_resource_type, p_url, p_thumbnail, p_tags,
    p_is_nepali_focused, p_difficulty_level, p_created_by
  )
  RETURNING id INTO v_resource_id;

  RETURN json_build_object(
    'success', true,
    'message', 'Resource created successfully',
    'resource_id', v_resource_id
  );
EXCEPTION
  WHEN OTHERS THEN
    RETURN json_build_object('success', false, 'error', 'Failed to create resource: ' || SQLERRM);
END;
$function$;

CREATE OR REPLACE FUNCTION public.create_wall_entry(
  p_title text,
  p_description text,
  p_created_by text,
  p_photo text DEFAULT NULL,
  p_achievement_date timestamp with time zone DEFAULT now(),
  p_user_id text DEFAULT NULL,
  p_tags text[] DEFAULT '{}'
)
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER
AS $function$
DECLARE
  v_entry_id text;
BEGIN
  INSERT INTO wall_of_fame (
    title, description, photo, achievement_date, user_id, created_by, tags
  )
  VALUES (
    p_title, p_description, p_photo, p_achievement_date, p_user_id, p_created_by, p_tags
  )
  RETURNING id INTO v_entry_id;

  RETURN json_build_object(
    'success', true,
    'message', 'Wall of fame entry created successfully',
    'entry_id', v_entry_id
  );
EXCEPTION
  WHEN OTHERS THEN
    RETURN json_build_object('success', false, 'error', 'Failed to create wall entry: ' || SQLERRM);
END;
$function$;

CREATE OR REPLACE FUNCTION public.create_badge(
  p_name text,
  p_description text,
  p_photo text DEFAULT NULL,
  p_banner text DEFAULT NULL,
  p_criteria text DEFAULT NULL
)
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER
AS $function$
DECLARE
  v_badge_id text;
BEGIN
  INSERT INTO badges (name, description, photo, banner, criteria)
  VALUES (p_name, p_description, p_photo, p_banner, p_criteria)
  RETURNING id INTO v_badge_id;

  RETURN json_build_object(
    'success', true,
    'message', 'Badge created successfully',
    'badge_id', v_badge_id
  );
EXCEPTION
  WHEN OTHERS THEN
    RETURN json_build_object('success', false, 'error', 'Failed to create badge: ' || SQLERRM);
END;
$function$;

CREATE OR REPLACE FUNCTION public.check_username_unique(p_username text)
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER
AS $function$
BEGIN
  IF EXISTS (SELECT 1 FROM users WHERE username = p_username) THEN
    RETURN json_build_object('success', false, 'message', 'Username already taken');
  END IF;
  
  RETURN json_build_object('success', true, 'message', 'Username available');
EXCEPTION
  WHEN OTHERS THEN
    RETURN json_build_object('success', false, 'error', 'Check failed: ' || SQLERRM);
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_club_stats()
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER
AS $function$
DECLARE
  v_total_users integer;
  v_total_events integer;
  v_total_projects integer;
  v_total_resources integer;
  v_role_counts json;
BEGIN
  SELECT COUNT(*) INTO v_total_users FROM users WHERE emailVerified = true;
  SELECT COUNT(*) INTO v_total_events FROM events WHERE is_active = true;
  SELECT COUNT(*) INTO v_total_projects FROM projects WHERE status = 'approved';
  SELECT COUNT(*) INTO v_total_resources FROM resources WHERE is_active = true;
  
  SELECT json_object_agg(role, count) INTO v_role_counts
  FROM (
    SELECT role, COUNT(*) as count 
    FROM users 
    WHERE emailVerified = true 
    GROUP BY role
  ) role_stats;

  RETURN json_build_object(
    'success', true,
    'stats', json_build_object(
      'total_users', v_total_users,
      'total_events', v_total_events,
      'total_projects', v_total_projects,
      'total_resources', v_total_resources,
      'role_distribution', v_role_counts
    )
  );
EXCEPTION
  WHEN OTHERS THEN
    RETURN json_build_object('success', false, 'error', 'Failed to get stats: ' || SQLERRM);
END;
$function$;

CREATE OR REPLACE FUNCTION public.validate_reset_token(
  p_reset_token text
)
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER
AS $function$
DECLARE
  v_user RECORD;
  v_clean_token text;
BEGIN
  v_clean_token := TRIM(p_reset_token);
  
  IF length(v_clean_token) != 64 OR v_clean_token !~ '^[a-fA-F0-9]+$' THEN
    RETURN json_build_object(
      'success', false, 
      'error', 'Invalid token format',
      'debug', json_build_object(
        'token_length', length(v_clean_token),
        'expected_length', 64,
        'token_format_valid', v_clean_token ~ '^[a-fA-F0-9]+$',
        'token_preview', LEFT(v_clean_token, 8) || '...'
      )
    );
  END IF;
  
  SELECT * INTO v_user FROM users 
  WHERE passwordResetToken = v_clean_token
    AND emailVerified = true
    AND passwordResetExpires > now();

  IF NOT FOUND THEN
    RETURN json_build_object(
      'success', false, 
      'error', 'Token not found or expired',
      'debug', json_build_object(
        'token_length', length(v_clean_token),
        'token_preview', LEFT(v_clean_token, 8) || '...'
      )
    );
  END IF;

  RETURN json_build_object(
    'success', true, 
    'message', 'Valid reset token',
    'user', json_build_object(
      'id', v_user.id,
      'username', v_user.username,
      'email', v_user.email
    )
  );
EXCEPTION
  WHEN OTHERS THEN
    RETURN json_build_object('success', false, 'error', 'Validation failed: ' || SQLERRM);
END;
$function$;

CREATE OR REPLACE FUNCTION public.create_or_update_social_user(
  p_email text,
  p_name text,
  p_image text DEFAULT NULL
)
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER
AS $function$
DECLARE
  v_user RECORD;
  v_username text;
  v_counter integer := 0;
  v_base_username text;
  v_badge_details JSON;
BEGIN
  SELECT * INTO v_user FROM users WHERE email = p_email;
  
  IF FOUND THEN
    UPDATE users SET 
      avatar = COALESCE(p_image, avatar),
      lastActiveAt = now(),
      updatedAt = now()
    WHERE id = v_user.id;
    
    SELECT json_agg(
      json_build_object(
        'id', b.id,
        'name', b.name,
        'description', b.description,
        'photo', b.photo,
        'banner', b.banner
      )
    ) INTO v_badge_details
    FROM badges b
    WHERE b.id = ANY(v_user.badges) AND b.is_active = true;
    
    RETURN json_build_object(
      'success', true,
      'user', json_build_object(
        'id', v_user.id,
        'email', v_user.email,
        'username', v_user.username,
        'displayName', v_user.displayName,
        'avatar', COALESCE(p_image, v_user.avatar),
        'emailVerified', v_user.emailVerified,
        'role', v_user.role,
        'bio', v_user.bio,
        'skills', v_user.skills,
        'badges', v_user.badges,
        'badgeDetails', COALESCE(v_badge_details, '[]'::json),
        'createdAt', v_user.createdAt,
        'lastActiveAt', now()
      )
    );
  END IF;

  v_base_username := lower(regexp_replace(split_part(COALESCE(p_name, split_part(p_email, '@', 1)), ' ', 1), '[^a-zA-Z0-9]', '', 'g'));
  v_username := v_base_username;
  
  WHILE EXISTS (SELECT 1 FROM users WHERE username = v_username) LOOP
    v_counter := v_counter + 1;
    v_username := v_base_username || v_counter::text;
  END LOOP;
  
  INSERT INTO users (
    email, 
    username, 
    displayName, 
    avatar, 
    emailVerified,
    role,
    badges,
    skills,
    password_hash  
  )
  VALUES (
    p_email, 
    v_username, 
    COALESCE(p_name, v_username), 
    p_image, 
    true,  
    'member', 
    '{}', 
    '{}', 
    'SOCIAL_LOGIN'  
  )
  RETURNING * INTO v_user;
  
  RETURN json_build_object(
    'success', true,
    'user', json_build_object(
      'id', v_user.id,
      'email', v_user.email,
      'username', v_user.username,
      'displayName', v_user.displayName,
      'avatar', v_user.avatar,
      'emailVerified', v_user.emailVerified,
      'role', v_user.role,
      'bio', v_user.bio,
      'skills', v_user.skills,
      'badges', v_user.badges,
      'badgeDetails', '[]'::json,
      'createdAt', v_user.createdAt,
      'lastActiveAt', v_user.lastActiveAt
    )
  );
  
EXCEPTION
  WHEN OTHERS THEN
    RETURN json_build_object('success', false, 'error', 'Failed to create/update social user: ' || SQLERRM);
END;
$function$;
