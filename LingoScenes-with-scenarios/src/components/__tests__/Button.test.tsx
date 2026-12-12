import React from 'react';
import { ActivityIndicator, Pressable, StyleSheet, Text } from 'react-native';
import { fireEvent, render, screen } from '@testing-library/react-native';
import * as Haptics from 'expo-haptics';
import { Button } from '@/components/Button';
import { colors } from '@/theme';

jest.mock('expo-haptics', () => ({
  impactAsync: jest.fn(() => Promise.resolve()),
  ImpactFeedbackStyle: { Light: 'light', Medium: 'medium', Heavy: 'heavy' },
}));

const impactAsync = Haptics.impactAsync as jest.Mock;

describe('Button', () => {
  beforeEach(() => {
    jest.clearAllMocks();
  });

  it('renders the label with button role and accessibility label', () => {
    render(<Button label="Continue" onPress={jest.fn()} />);

    const button = screen.getByRole('button', { name: 'Continue' });
    expect(button).toBeTruthy();
    expect(screen.getByText('Continue')).toBeTruthy();
  });

  it('calls onPress when pressed', () => {
    const onPress = jest.fn();
    render(<Button label="Go" onPress={onPress} />);

    fireEvent.press(screen.getByRole('button', { name: 'Go' }));

    expect(onPress).toHaveBeenCalledTimes(1);
  });

  it('triggers a light haptic impact on press', () => {
    render(<Button label="Go" onPress={jest.fn()} />);

    fireEvent.press(screen.getByRole('button', { name: 'Go' }));

    expect(impactAsync).toHaveBeenCalledWith('light');
  });

  it('does not call onPress or haptics when disabled', () => {
    const onPress = jest.fn();
    render(<Button label="Go" onPress={onPress} disabled />);

    fireEvent.press(screen.getByRole('button', { name: 'Go' }));

    expect(onPress).not.toHaveBeenCalled();
    expect(impactAsync).not.toHaveBeenCalled();
  });

  it('reports disabled accessibility state when disabled', () => {
    render(<Button label="Go" onPress={jest.fn()} disabled />);

    expect(screen.getByRole('button', { name: 'Go' }).props.accessibilityState).toEqual({ disabled: true });
  });

  it('shows a spinner instead of the label while loading and blocks presses', () => {
    const onPress = jest.fn();
    render(<Button label="Save" onPress={onPress} loading />);

    expect(screen.queryByText('Save')).toBeNull();
    expect(screen.UNSAFE_queryByType(ActivityIndicator)).toBeTruthy();

    fireEvent.press(screen.getByRole('button', { name: 'Save' }));
    expect(onPress).not.toHaveBeenCalled();
  });

  it('renders the label when not loading', () => {
    render(<Button label="Save" onPress={jest.fn()} />);

    expect(screen.getByText('Save')).toBeTruthy();
    expect(screen.UNSAFE_queryByType(ActivityIndicator)).toBeNull();
  });

  it('defaults to the primary variant', () => {
    render(<Button label="Primary" onPress={jest.fn()} />);

    const label = StyleSheet.flatten(screen.getByText('Primary').props.style);
    expect(label.color).toBe(colors.textInverse);
    expect(label.fontWeight).toBe('600');
  });

  it.each(['secondary', 'ghost', 'danger'] as const)('renders the %s variant label', (variant) => {
    render(<Button label={variant} onPress={jest.fn()} variant={variant} />);

    expect(screen.getByText(variant)).toBeTruthy();
  });

  it('exposes the testID', () => {
    render(<Button label="Go" onPress={jest.fn()} testID="go-button" />);

    expect(screen.getByTestId('go-button')).toBeTruthy();
  });

  it('forwards the ref to the underlying Pressable', () => {
    const ref = React.createRef<React.ElementRef<typeof Pressable>>();
    render(<Button ref={ref} label="Go" onPress={jest.fn()} />);

    expect(ref.current).not.toBeNull();
  });

  it('still calls onPress when haptics fail', async () => {
    impactAsync.mockReturnValueOnce(Promise.reject(new Error('no haptics')));
    const onPress = jest.fn();
    render(<Button label="Go" onPress={onPress} />);

    fireEvent.press(screen.getByRole('button', { name: 'Go' }));

    expect(onPress).toHaveBeenCalledTimes(1);
    await Promise.resolve();
  });
});
