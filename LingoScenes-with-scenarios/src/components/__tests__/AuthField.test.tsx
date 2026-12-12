import React from 'react';
import { fireEvent, render, screen } from '@testing-library/react-native';
import { AuthField } from '@/components/AuthField';

function renderField(overrides: Partial<React.ComponentProps<typeof AuthField>> = {}) {
  const onChangeText = jest.fn();
  const props = {
    label: 'Email',
    value: '',
    onChangeText,
    ...overrides,
  };
  render(<AuthField {...props} />);
  return { onChangeText };
}

describe('AuthField', () => {
  it('renders the label text', () => {
    renderField({ label: 'Email' });

    expect(screen.getByText('Email')).toBeTruthy();
  });

  it('shows the placeholder when provided', () => {
    renderField({ placeholder: 'you@example.com' });

    expect(screen.getByPlaceholderText('you@example.com')).toBeTruthy();
  });

  it('displays the controlled value', () => {
    renderField({ value: 'hello@lingo.app' });

    expect(screen.getByLabelText('Email').props.value).toBe('hello@lingo.app');
  });

  it('calls onChangeText with the new text when the user types', () => {
    const { onChangeText } = renderField();

    fireEvent.changeText(screen.getByLabelText('Email'), 'a@b.co');

    expect(onChangeText).toHaveBeenCalledTimes(1);
    expect(onChangeText).toHaveBeenCalledWith('a@b.co');
  });

  it('uses the label as the accessibility label by default', () => {
    renderField({ label: 'Username' });

    expect(screen.getByLabelText('Username')).toBeTruthy();
  });

  it('uses a custom accessibilityLabel when provided', () => {
    renderField({ label: 'Email', accessibilityLabel: 'Email address input' });

    expect(screen.getByLabelText('Email address input')).toBeTruthy();
    expect(screen.queryByLabelText('Email')).toBeNull();
  });

  it('defaults keyboardType to "default" and autoCapitalize to "none"', () => {
    renderField();

    const input = screen.getByLabelText('Email');
    expect(input.props.keyboardType).toBe('default');
    expect(input.props.autoCapitalize).toBe('none');
    expect(input.props.autoCorrect).toBe(false);
  });

  it('passes keyboardType and autoComplete through to the input', () => {
    renderField({ keyboardType: 'email-address', autoComplete: 'email' });

    const input = screen.getByLabelText('Email');
    expect(input.props.keyboardType).toBe('email-address');
    expect(input.props.autoComplete).toBe('email');
  });

  describe('non-secure fields', () => {
    it('does not render a show/hide password toggle', () => {
      renderField();

      expect(screen.queryByLabelText('Show password')).toBeNull();
      expect(screen.queryByLabelText('Hide password')).toBeNull();
    });

    it('keeps secureTextEntry disabled', () => {
      renderField();

      expect(screen.getByLabelText('Email').props.secureTextEntry).toBe(false);
    });
  });

  describe('secure fields', () => {
    it('starts hidden with a "Show password" toggle', () => {
      renderField({ label: 'Password', secureTextEntry: true });

      expect(screen.getByLabelText('Password').props.secureTextEntry).toBe(true);
      expect(screen.getByLabelText('Show password')).toBeTruthy();
    });

    it('reveals the password when the toggle is pressed', () => {
      renderField({ label: 'Password', secureTextEntry: true });

      fireEvent.press(screen.getByLabelText('Show password'));

      expect(screen.getByLabelText('Password').props.secureTextEntry).toBe(false);
      expect(screen.getByLabelText('Hide password')).toBeTruthy();
    });

    it('hides the password again on a second press', () => {
      renderField({ label: 'Password', secureTextEntry: true });

      fireEvent.press(screen.getByLabelText('Show password'));
      fireEvent.press(screen.getByLabelText('Hide password'));

      expect(screen.getByLabelText('Password').props.secureTextEntry).toBe(true);
      expect(screen.getByLabelText('Show password')).toBeTruthy();
    });

    it('does not change the value when toggling visibility', () => {
      const { onChangeText } = renderField({
        label: 'Password',
        value: 'secret123',
        secureTextEntry: true,
      });

      fireEvent.press(screen.getByLabelText('Show password'));

      expect(onChangeText).not.toHaveBeenCalled();
      expect(screen.getByLabelText('Password').props.value).toBe('secret123');
    });
  });
});
